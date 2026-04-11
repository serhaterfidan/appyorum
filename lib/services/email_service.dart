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
    const String domain = 'mail.appyorum.com';
    
    // Geriye dönük Mailgun API anahtarının eklendiğini kontrol et (hata fırlatmaması için)
    if (AppConstants.mailgunApiKey == 'BURAYA_MAILGUN_API_KEY_GELECEK') {
      debugPrint('Mailgun API Key eksik, mail gönderimi atlandı.');
      return; 
    }

    final url = Uri.parse('https://api.mailgun.net/v3/$domain/messages');
    final authToken = base64Encode(utf8.encode('api:${AppConstants.mailgunApiKey}'));
    
    // QR Code for Binance transfer (Removed ampersands to prevent HTML entity parsing breaks in Gmail Proxy)
    final qrCodeUrl = 'https://quickchart.io/qr?text=$bep20Address';

    final request = http.MultipartRequest('POST', url)
      ..headers['Authorization'] = 'Basic $authToken'
      ..fields['from'] = 'AppYorum Sistem <iletisim@mail.appyorum.com>'
      ..fields['to'] = targetEmail
      ..fields['subject'] = 'Sistem Bildirimi: Yeni Cekim Talebi - ${DateTime.now().millisecondsSinceEpoch}'
      ..fields['text'] = '''
Yeni Çekim Talebi (AppYorum Sistem Bildirimi)

Gönderilecek Tutar: ₺${amountTry.toStringAsFixed(2)}
Kullanıcı (E-posta): $userEmail
İstenilen USDT (BEP20) Adresi: $bep20Address

Bu mesaj otomatik olarak oluşturulmuştur.
'''
      ..fields['html'] = '''
          <div style="font-family: sans-serif; max-width: 500px; margin: auto; padding: 20px; border: 1px solid #ddd; border-radius: 10px;">
            <h2 style="color: #7C3AED;">Sistem Bildirimi: Çekim Talebi</h2>
            <p><strong>Gönderilecek Tutar:</strong> ₺${amountTry.toStringAsFixed(2)}</p>
            <p><strong>Kullanıcı:</strong> $userEmail</p>
            <hr />
            <p style="font-size: 13px; color: #555;">Kullanıcının talep ettiği USDT (BEP20) Adresi:</p>
            <div style="background-color: #f7f7f7; padding: 12px; border-radius: 6px; word-break: break-all; font-family: monospace; font-size: 14px; font-weight: bold;">
              $bep20Address
            </div>
            
            <p style="text-align: center; margin-top: 20px;">
              <strong>Hızlı İşlem İçin QR Kodunu Okutun:</strong><br><br>
              <img src="$qrCodeUrl" alt="Cüzdan Adresi QR" width="250" height="250" style="border-radius: 10px; width: 250px; height: 250px; border: 2px solid #00D1B2;" />
            </p>
          </div>
        ''';

    final response = await request.send();

    if (response.statusCode != 200) {
      final respBody = await response.stream.bytesToString();
      debugPrint('Mail Gönderilemedi: ${response.statusCode} - $respBody');
    } else {
      debugPrint('Mail Başarıyla Gönderildi: $targetEmail');
    }
  }
}
