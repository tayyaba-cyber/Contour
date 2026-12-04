import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import '../models/store.dart';

class Notify {
  static final _n = FlutterLocalNotificationsPlugin();
  static String lastQuote = '';

  static NotificationDetails _det(String sound) {
    if (sound == 'chime') {
      return NotificationDetails(
        android: AndroidNotificationDetails('contour_chime', 'Contour (soft chime)', importance: Importance.high, priority: Priority.high, sound: const RawResourceAndroidNotificationSound('soft_chime')),
        iOS: const DarwinNotificationDetails(),
      );
    }
    if (sound == 'silent') {
      return const NotificationDetails(
        android: AndroidNotificationDetails('contour_vibrate', 'Contour (silent / vibrate)', importance: Importance.defaultImportance, priority: Priority.defaultPriority, playSound: false, enableVibration: true),
        iOS: DarwinNotificationDetails(presentSound: false),
      );
    }
    return const NotificationDetails(
      android: AndroidNotificationDetails('contour', 'Contour reminders', importance: Importance.high, priority: Priority.high),
      iOS: DarwinNotificationDetails(),
    );
  }

  static Future<void> init() async {
    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Karachi'));
    await _n.initialize(const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher'), iOS: DarwinInitializationSettings()));
    await _n.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();
  }

  static tz.TZDateTime _next(int h, int m, {bool skipToday = false, int? weekday}) {
    final now = tz.TZDateTime.now(tz.local);
    var t = tz.TZDateTime(tz.local, now.year, now.month, now.day, h, m);
    if (weekday != null) {
      while (t.weekday != weekday || t.isBefore(now)) {
        t = t.add(const Duration(days: 1));
      }
      return t;
    }
    if (skipToday || t.isBefore(now)) t = t.add(const Duration(days: 1));
    return t;
  }

  static Future<void> _at(int id, String title, String body, tz.TZDateTime t, DateTimeComponents c, String sound) => _n.zonedSchedule(
      id, title, body, t, _det(sound),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
      matchDateTimeComponents: c);

  static int _mins(String v, int fallback) {
    final p = v.split(':');
    final h = int.tryParse(p.first.trim()), m = p.length > 1 ? int.tryParse(p[1].trim()) : 0;
    if (h == null || m == null) return fallback;
    return h * 60 + m;
  }

  /// Rebuilt on every data change: items already done today are pushed to tomorrow.
  static Future<void> reschedule(Store s) async {
    try {
      await _n.cancelAll();
      if (s.uid == null || s.s['nAll'] != true) return;
      final sound = '${s.s['sound']}';
      final k = s.key();
      final x = s.day(k);
      final st = x['st'] as Map;
      int i = 0;
      for (final r in s.d['routine']) {
        final done = st[r['id']] == 'done' || st[r['id']] == 'skipped';
        final total = (r['h'] as int) * 60 + (r['m'] as int) + 15;
        await _at(++i, 'Still pending', '${r['title']} - tap to log it.', _next((total ~/ 60) % 24, total % 60, skipToday: done), DateTimeComponents.time, sound);
      }
      // Smart water reminders: every 2 hours between wake-up and bedtime.
      if (s.s['nWater'] == true) {
        final wake = _mins('${s.s['wake']}', 660);
        var bed = _mins('${s.s['bed']}', 180);
        if (bed <= wake) bed += 1440;
        final reached = (x['water'] as num) >= s.waterGoal;
        var n = 0;
        for (var t = wake + 90; t < bed - 20 && n < 10; t += 120, n++) {
          await _at(200 + n, 'Water check', 'Time for a glass of water 💧', _next((t ~/ 60) % 24, t % 60, skipToday: reached), DateTimeComponents.time, sound);
        }
      }
      if (s.s['nQuote'] == true) {
        final wake = _mins('${s.s['wake']}', 660);
        await _at(300, 'Your daily glow ✨', lastQuote.isEmpty ? 'Little steps, lovely progress. You are doing great ♡' : lastQuote, _next((wake ~/ 60) % 24, wake % 60), DateTimeComponents.time, sound);
      }
      if (s.s['nStreak'] == true) {
        await _at(301, 'Protect your streak 🔥', 'Nothing logged yet today - a quick log keeps your streak alive.', _next(22, 30, skipToday: s.kcal(k) > 0), DateTimeComponents.time, sound);
      }
      await _at(102, 'Weekly inch check-in', 'Time to log waist, belly, hips and thigh.', _next(20, 0, weekday: DateTime.sunday), DateTimeComponents.dayOfWeekAndTime, sound);
    } catch (_) {}
  }

  static Future<void> cancelAll() async {
    try {
      await _n.cancelAll();
    } catch (_) {}
  }
}
