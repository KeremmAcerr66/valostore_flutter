import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;

class FeedbackSender {
  static const _accessKey = 'c1455754-e77c-4a60-a9b7-6d9a7cc68725';

  static Future<(bool, String)> sendFeedback(String message) async {
    try {
      final deviceInfo =
          '${Platform.operatingSystem.toUpperCase()} (${Platform.operatingSystemVersion})';
      final resp = await http.post(
        Uri.parse('https://api.web3forms.com/submit'),
        headers: {
          'Content-Type': 'application/json; charset=utf-8',
          'Accept': 'application/json',
          'User-Agent':
          'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1',
          'Origin': 'http://localhost',
          'Referer': 'http://localhost/',
        },
        body: jsonEncode({
          'access_key': _accessKey,
          'subject': 'ValoStore Yeni Geri Bildirim',
          'from_name': 'ValoStore Flutter',
          'message': '$message\n\n---\nCihaz: $deviceInfo',
        }),
      );

      final decoded = jsonDecode(resp.body) as Map<String, dynamic>?;
      final ok = resp.statusCode == 200 && decoded?['success'] == true;
      if (ok) {
        return (true, 'Geri bildirimin gönderildi, teşekkürler!');
      }
      final msg = (decoded?['message'] as String?) ?? 'HTTP ${resp.statusCode}';
      return (false, 'Gönderilemedi ($msg).');
    } catch (e) {
      return (false, 'Bağlantı hatası: $e');
    }
  }
}