import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../config.dart';

/// Sends registration rows to the admin Google Sheet (Apps Script web app).
/// Rows are queued on the phone and retried until delivered, so offline sign-ups are not lost.
class SheetLogger {
  static const _k = 'sheetQ';
  static bool _busy = false;

  static Future<void> log(Map<String, dynamic> row) async {
    if (kSheetWebhookUrl.isEmpty) return;
    final p = await SharedPreferences.getInstance();
    final q = p.getStringList(_k) ?? <String>[];
    q.add(jsonEncode(row));
    if (q.length > 50) q.removeAt(0);
    await p.setStringList(_k, q);
    await flush();
  }

  static Future<void> flush() async {
    if (kSheetWebhookUrl.isEmpty || _busy) return;
    _busy = true;
    try {
      final p = await SharedPreferences.getInstance();
      final q = List<String>.from(p.getStringList(_k) ?? <String>[]);
      while (q.isNotEmpty) {
        final body = jsonEncode({...jsonDecode(q.first) as Map<String, dynamic>, 'secret': kSheetSecret});
        final r = await http
            .post(Uri.parse(kSheetWebhookUrl), headers: {'Content-Type': 'text/plain;charset=utf-8'}, body: body)
            .timeout(const Duration(seconds: 20));
        // Apps Script answers with a 302 redirect after it has already saved the row.
        if (r.statusCode >= 200 && r.statusCode < 400) {
          q.removeAt(0);
          await p.setStringList(_k, q);
        } else {
          break;
        }
      }
    } catch (_) {
      // offline or temporary failure: stays queued, retried on next app start / next event
    } finally {
      _busy = false;
    }
  }
}
