import 'package:firebase_remote_config/firebase_remote_config.dart';
import '../config.dart';

/// Firebase Remote Config wrapper. Every value has a safe in-code fallback.
class Remote {
  static String model = kDefaultAiModel;
  static String provider = kDefaultAiProvider;
  static String latest = kAppVersion;
  static String url = '';
  static bool force = false;

  static Future<void> init() async {
    try {
      final rc = FirebaseRemoteConfig.instance;
      await rc.setConfigSettings(RemoteConfigSettings(
        fetchTimeout: const Duration(seconds: 8),
        minimumFetchInterval: const Duration(minutes: 30),
      ));
      await rc.setDefaults({
        'active_ai_model': kDefaultAiModel,
        'active_ai_provider': kDefaultAiProvider,
        'latest_app_version': kAppVersion,
        'update_download_url': '',
        'force_update': false,
      });
      try {
        await rc.fetchAndActivate();
      } catch (_) {}
      final m = rc.getString('active_ai_model').trim();
      final p = rc.getString('active_ai_provider').trim();
      final l = rc.getString('latest_app_version').trim();
      if (m.isNotEmpty) model = m;
      if (p.isNotEmpty) provider = p;
      if (l.isNotEmpty) latest = l;
      url = rc.getString('update_download_url').trim();
      force = rc.getBool('force_update');
    } catch (_) {}
  }

  static int _cmp(String a, String b) {
    List<int> p(String v) => v.split('+').first.split('.').map((e) => int.tryParse(e.trim()) ?? 0).toList();
    final x = p(a), y = p(b);
    for (var i = 0; i < 3; i++) {
      final xi = i < x.length ? x[i] : 0, yi = i < y.length ? y[i] : 0;
      if (xi != yi) return xi.compareTo(yi);
    }
    return 0;
  }

  static bool get updateAvailable => _cmp(latest, kAppVersion) > 0;
}
