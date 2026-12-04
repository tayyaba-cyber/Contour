import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/store.dart';
import 'ai_service.dart';

/// Long-term AI memory: users/{uid}/ai_memory/user_memory_summary  (summary + recent chat).
class AiMemory {
  String summary = '';
  List<ChatMsg> chat = [];
  int unsummarized = 0;

  static DocumentReference<Map<String, dynamic>>? _ref(Store s) => s.uid == null ? null : FirebaseFirestore.instance.collection('users').doc(s.uid).collection('ai_memory').doc('user_memory_summary');

  static Future<AiMemory> load(Store s) async {
    final m = AiMemory();
    final p = await SharedPreferences.getInstance();
    Map? data;
    final raw = p.getString('ai_${s.uid}');
    if (raw != null) data = jsonDecode(raw) as Map;
    try {
      final snap = await _ref(s)?.get().timeout(const Duration(seconds: 6));
      if (snap != null && snap.exists) data = Map<String, dynamic>.from(jsonDecode(jsonEncode(snap.data())) as Map);
    } catch (_) {}
    if (data != null) {
      m.summary = '${data['summary'] ?? ''}';
      m.chat = [for (final c in (data['chat'] as List? ?? [])) ChatMsg.fromJson(c as Map)];
    }
    return m;
  }

  Future<void> save(Store s) async {
    if (chat.length > 40) chat = chat.sublist(chat.length - 40);
    final data = {'summary': summary, 'chat': chat.map((c) => c.toJson()).toList()};
    final p = await SharedPreferences.getInstance();
    await p.setString('ai_${s.uid}', jsonEncode(data));
    try {
      _ref(s)?.set({...data, 'updatedAt': FieldValue.serverTimestamp()}).catchError((_) {});
    } catch (_) {}
  }

  /// Lightweight background update: merges the latest messages into the summary.
  Future<void> refreshSummary(Store s) async {
    if (unsummarized == 0 || chat.isEmpty) return;
    final n = unsummarized;
    try {
      final recent = chat.sublist(chat.length - (n * 2 > chat.length ? chat.length : n * 2));
      final updated = await Ai.service(s).summarizeMemory(oldMemory: summary, recent: recent);
      summary = updated.trim();
      unsummarized = 0;
      await save(s);
    } catch (_) {}
  }
}
