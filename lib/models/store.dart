import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// All app data. Kept as one JSON map `d` (same shape as before), cached locally per user
/// and mirrored to Cloud Firestore: users/{uid} (everything except days) + users/{uid}/days/{yyyy-MM-dd}.
class Store extends ChangeNotifier {
  late SharedPreferences _p;
  Map<String, dynamic> d = {};
  String? uid;
  Timer? _deb;
  final Map<String, String> _synced = {};

  static List<Map<String, dynamic>> _defaults() => [
        {'id': '1', 'title': 'Soaked Chia Seeds', 'h': 11, 'm': 0, 'kcal': 75},
        {'id': '2', 'title': '2 Boiled Eggs + Salad / Bhonay Hoye Chanay', 'h': 14, 'm': 0, 'kcal': 180},
        {'id': '3', 'title': '1 Roti + Less-Oily Salan OR Half Plate Biryani + 1 Chicken Piece', 'h': 20, 'm': 0, 'kcal': 500},
        {'id': '4', 'title': '15-Minute Walk', 'h': 21, 'm': 0, 'kcal': 0},
        {'id': '5', 'title': '1/2 to 1 tsp Ajwain + Warm Water', 'h': 22, 'm': 0, 'kcal': 5},
        {'id': '6', 'title': '1 Cup Unsweetened Vital Lemon Green Tea', 'h': 0, 'm': 0, 'kcal': 0},
      ];

  static List<Map<String, dynamic>> _starterQuick() => [
        {'id': 'q1', 'name': '2 packs Super biscuits', 'kcal': 500, 'icon': 'biscuit'},
        {'id': 'q2', 'name': 'Medium fries', 'kcal': 360, 'icon': 'fries'},
        {'id': 'q3', 'name': 'Anda shami burger', 'kcal': 450, 'icon': 'burger'},
        {'id': 'q4', 'name': 'Chips / ice cream', 'kcal': 280, 'icon': 'icecream'},
      ];

  static Map<String, dynamic> defaultSettings() => {
        'target': 1150, 'water': 2750, 'key': '', 'provider': 'gemini', 'wake': '11:00', 'bed': '03:00',
        'name': '', 'email': '', 'glass': 250, 'weightNow': '', 'weightTarget': '', 'height': '',
        'theme': 'light', 'accent': 'pink',
        'nAll': true, 'nWater': true, 'nQuote': true, 'nStreak': true, 'sound': 'default',
        'customOn': false, 'model': '',
      };

  void _ensure() {
    d.putIfAbsent('routine', _defaults);
    d.putIfAbsent('days', () => {});
    d.putIfAbsent('measures', () => []);
    d.putIfAbsent('weights', () => []);
    d.putIfAbsent('quick', _starterQuick);
    d.putIfAbsent('events', () => []);
    d.putIfAbsent('s', () => <String, dynamic>{});
    final s = d['s'] as Map;
    defaultSettings().forEach((k, v) => s.putIfAbsent(k, () => v));
  }

  Future<void> init() async {
    _p = await SharedPreferences.getInstance();
    _ensure();
  }

  // ---------------- account / cloud ----------------
  Future<void> attach(String userId, {String? name, String? email}) async {
    uid = userId;
    _synced.clear();
    var raw = _p.getString('d_$userId');
    // First account on a phone that already has pre-login data: adopt it once.
    if (raw == null && _p.getString('d') != null && _p.getString('legacyClaimed') == null) {
      raw = _p.getString('d');
      await _p.setString('legacyClaimed', userId);
    }
    d = raw == null ? {} : Map<String, dynamic>.from(jsonDecode(raw) as Map);
    _ensure();
    await _pull();
    final s = d['s'] as Map;
    if (name != null && name.trim().isNotEmpty && '${s['name']}'.trim().isEmpty) s['name'] = name.trim();
    if (email != null && email.isNotEmpty) s['email'] = email;
    await _p.setString('d_$userId', jsonEncode(d));
    notifyListeners();
    _schedulePush();
  }

  void detach() {
    _deb?.cancel();
    uid = null;
    d = {};
    _synced.clear();
    _ensure();
    notifyListeners();
  }

  Future<void> _pull() async {
    final id = uid;
    if (id == null) return;
    try {
      final ref = FirebaseFirestore.instance.collection('users').doc(id);
      final snap = await ref.get().timeout(const Duration(seconds: 10));
      final localU = (d['u'] as num?)?.toInt() ?? 0;
      final cloudU = snap.exists ? ((snap.data()?['u'] as num?)?.toInt() ?? 0) : -1;
      if (snap.exists && cloudU > localU) {
        final localKey = '${(d['s'] as Map)['key'] ?? ''}';
        final data = Map<String, dynamic>.from(jsonDecode(jsonEncode(snap.data()!['data'] ?? {})) as Map);
        final ds = await ref.collection('days').get().timeout(const Duration(seconds: 20));
        final days = <String, dynamic>{for (final x in ds.docs) x.id: jsonDecode(jsonEncode(x.data()))};
        d = {...data, 'days': days};
        _ensure();
        (d['s'] as Map)['key'] = localKey;
        _synced['_main'] = jsonEncode(_mainData());
        for (final e in days.entries) {
          _synced[e.key] = jsonEncode(e.value);
        }
      } else if (d['u'] == null) {
        d['u'] = DateTime.now().millisecondsSinceEpoch;
      }
    } catch (_) {
      // offline: keep local copy; it is pushed automatically later
    }
  }

  /// Everything except per-day logs. The optional personal API key never leaves the phone.
  Map<String, dynamic> _mainData() {
    final m = Map<String, dynamic>.from(d)..remove('days');
    m['s'] = Map<String, dynamic>.from(d['s'] as Map)..['key'] = '';
    return m;
  }

  void _schedulePush() {
    _deb?.cancel();
    _deb = Timer(const Duration(seconds: 2), _push);
  }

  void _push() {
    final id = uid;
    if (id == null) return;
    try {
      final ref = FirebaseFirestore.instance.collection('users').doc(id);
      final main = _mainData();
      final mj = jsonEncode(main);
      if (_synced['_main'] != mj) {
        final sMap = d['s'] as Map;
        ref.set({
          'data': main,
          'u': d['u'] ?? DateTime.now().millisecondsSinceEpoch,
          'name': sMap['name'],
          'email': sMap['email'],
          'updatedAt': FieldValue.serverTimestamp(),
        }).catchError((_) {});
        _synced['_main'] = mj;
      }
      for (final e in (d['days'] as Map).entries) {
        final j = jsonEncode(e.value);
        if (_synced['${e.key}'] != j) {
          ref.collection('days').doc('${e.key}').set(Map<String, dynamic>.from(e.value as Map)).catchError((_) {});
          _synced['${e.key}'] = j;
        }
      }
    } catch (_) {}
  }

  Future<void> save() async {
    d['u'] = DateTime.now().millisecondsSinceEpoch;
    if (uid != null) await _p.setString('d_$uid', jsonEncode(d));
    notifyListeners();
    _schedulePush();
  }

  // ---------------- settings helpers ----------------
  Map get s => d['s'];
  int get target => (s['target'] as num).toInt();
  int get waterGoal => (s['water'] as num).toInt();
  int get glass => (s['glass'] as num).toInt().clamp(50, 1000).toInt();
  int glasses(int ml) => (ml / glass).round();
  int get goalGlasses => (waterGoal / glass).round() < 1 ? 1 : (waterGoal / glass).round();
  String get name => '${s['name'] ?? ''}'.trim();

  /// Day rolls over at 4 AM so 12-3 AM still counts toward the previous day.
  String key([int back = 0]) => DateFormat('yyyy-MM-dd').format(DateTime.now().subtract(Duration(hours: 4, days: back)));

  Map day(String k) => (d['days'] as Map).putIfAbsent(k, () => {'st': {}, 'water': 0, 'walk': 0, 'extras': []});

  // ---------------- special events ----------------
  Map? eventFor(String k) {
    for (final e in (d['events'] as List)) {
      if (e['date'] == k) return e as Map;
    }
    return null;
  }

  int targetFor(String k) {
    final e = eventFor(k);
    if (e != null && e['type'] == 'extra') return target + ((e['extra'] as num?)?.toInt() ?? 0);
    return target;
  }

  void upsertEvent(String? id, String title, String date, String type, int extra) {
    final l = d['events'] as List;
    final item = {'id': id ?? DateTime.now().millisecondsSinceEpoch.toString(), 'title': title, 'date': date, 'type': type, 'extra': extra};
    final i = l.indexWhere((e) => e['id'] == id);
    i >= 0 ? l[i] = item : l.add(item);
    l.sort((a, b) => '${a['date']}'.compareTo('${b['date']}'));
    save();
  }

  void delEvent(String id) {
    (d['events'] as List).removeWhere((e) => e['id'] == id);
    save();
  }

  // ---------------- calories / streak (original logic kept) ----------------
  int kcal(String k) {
    final x = day(k);
    int t = 0;
    for (final r in d['routine']) {
      if (x['st'][r['id']] == 'done') t += (r['kcal'] as num).toInt();
    }
    for (final e in x['extras']) {
      t += (e['kcal'] as num).toInt();
    }
    return t;
  }

  bool ok(String k) {
    final e = eventFor(k);
    if (e != null && e['type'] == 'protect') return true; // streak protection / reward day
    return kcal(k) > 0 && kcal(k) <= targetFor(k);
  }

  int get streak {
    int c = 0;
    for (var i = 0; i < 365; i++) {
      if (ok(key(i))) {
        c++;
      } else if (i > 0) {
        break;
      }
    }
    return c;
  }

  int get weekWins => List.generate(7, (i) => key(i)).where(ok).length;

  void setSt(String id, String st) {
    final m = day(key())['st'];
    m[id] = m[id] == st ? 'pending' : st;
    save();
  }

  void bump(String field, int v) {
    final x = day(key());
    x[field] = ((x[field] as num) + v).clamp(0, 99999);
    save();
  }

  void addExtra(String name, int kcal) {
    day(key())['extras'].add({'name': name, 'kcal': kcal});
    save();
  }

  void delExtra(int i) {
    day(key())['extras'].removeAt(i);
    save();
  }

  // ---------------- custom quick-adds ----------------
  void upsertQuick(String? id, String name, int kcal, String icon) {
    final l = d['quick'] as List;
    final item = {'id': id ?? DateTime.now().millisecondsSinceEpoch.toString(), 'name': name, 'kcal': kcal, 'icon': icon};
    final i = l.indexWhere((q) => q['id'] == id);
    i >= 0 ? l[i] = item : l.add(item);
    save();
  }

  void delQuick(String id) {
    (d['quick'] as List).removeWhere((q) => q['id'] == id);
    save();
  }

  // ---------------- routine ----------------
  void upsertRoutine(String? id, String title, int kcal, int h, int m) {
    final l = d['routine'] as List;
    final item = {'id': id ?? DateTime.now().millisecondsSinceEpoch.toString(), 'title': title, 'h': h, 'm': m, 'kcal': kcal};
    final i = l.indexWhere((r) => r['id'] == id);
    i >= 0 ? l[i] = item : l.add(item);
    int k(Map r) => ((r['h'] as int) < 4 ? (r['h'] as int) + 24 : r['h'] as int) * 60 + (r['m'] as int);
    l.sort((a, b) => k(a).compareTo(k(b)));
    save();
  }

  void delRoutine(String id) {
    (d['routine'] as List).removeWhere((r) => r['id'] == id);
    save();
  }

  // ---------------- body data ----------------
  void addMeasure(Map<String, dynamic> m) {
    d['measures'].add({...m, 'date': DateTime.now().toIso8601String()});
    save();
  }

  void addWeight(double kg) {
    d['weights'].add({'date': DateTime.now().toIso8601String(), 'kg': kg});
    save();
  }

  void delMeasure(int i) {
    final l = d['measures'] as List;
    if (i >= 0 && i < l.length) l.removeAt(i);
    save();
  }

  void delWeight(int i) {
    final l = d['weights'] as List;
    if (i >= 0 && i < l.length) l.removeAt(i);
    save();
  }
}
