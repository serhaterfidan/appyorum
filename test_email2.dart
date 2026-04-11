import 'dart:convert';
import 'package:http/http.dart' as http;

void main() async {
  const String targetEmail = 'betulusluagency@gmail.com';
  const String domain = 'sandbox87a26811fce34bc5a56ad5b89644f845.mailgun.org';
  const String mailgunApiKey = 'bdb9b6f05efc3e48cc58d638481bf648-415ae7fb-f968fc69';
  
  final url = Uri.parse('https://api.mailgun.net/v3/$domain/messages');
  final authToken = base64Encode(utf8.encode('api:$mailgunApiKey'));
  final bep20Address = '0x1234567890abcdef1234567890abcdef12345678';
  final qrCodeUrl = 'https://chart.googleapis.com/chart?chs=250x250&cht=qr&chl=$bep20Address';
  
  final response = await http.post(
    url,
    headers: {
      'Authorization': 'Basic $authToken',
    },
    body: {
      'from': 'AppYorum Sistem <postmaster@sandbox87a26811fce34bc5a56ad5b89644f845.mailgun.org>',
      'to': targetEmail,
      'subject': 'TEST FLUTTER 2',
      'html': 'test <img src="$qrCodeUrl" />',
    },
  );
  
  print('Code: ${response.statusCode}');
  print('Body: ${response.body}');
}
