import 'dart:convert';
import 'dart:typed_data';
import 'package:firebase_ai/firebase_ai.dart';
import 'package:http/http.dart' as http;
import '../models/store.dart';
import 'remote.dart';

class AiException implements Exception {
  final String message;
  AiException(this.message);
  @override
  String toString() => message;
}

class ChatMsg {
  final String role; // 'user' or 'model'
  final String text;
  ChatMsg(this.role, this.text);
  Map<String, dynamic> toJson() => {'r': role, 't': text};
  static ChatMsg fromJson(Map m) => ChatMsg('${m['r']}', '${m['t']}');
}

String friendlyAiError(Object e) {
  if (e is AiException) return e.message;
  final s = e.toString().toLowerCase();
  if (s.contains('quota') || s.contains('429') || s.contains('resource_exhausted') || s.contains('rate limit') || s.contains('too many requests')) {
    return 'The AI is taking a short break (free usage limit reached). Please try again in a few minutes ♡';
  }
  if (s.contains('socketexception') || s.contains('host lookup') || s.contains('network') || s.contains('timeout') || s.contains('timed out')) {
    return 'I can\'t reach the AI right now. Please check your internet connection and try again.';
  }
  if (s.contains('403') || s.contains('permission') || s.contains('app check') || s.contains('api not enabled') || s.contains('not enabled')) {
    return 'AI access is not switched on for this app yet. (Owner: enable Firebase AI Logic - see the setup guide.)';
  }
  return 'Something went wrong with the AI. Please try again in a moment.';
}

/// Every AI feature goes through this interface. To switch provider/model,
/// write another implementation and select it in [Ai.service] (or via Remote Config flag).
abstract class AiNutritionService {
  Future<Map<String, dynamic>> analyzeFood(Uint8List img, String hint);
  Future<String> dieticianReply({required String message, required List<ChatMsg> history, required String context, required String memory});
  Future<String> summarizeMemory({required String oldMemory, required List<ChatMsg> recent});
  Future<String> motivation(String context);
}

const _foodPrompt = 'Identify the food in this image (optional user hint: "%HINT%") and estimate calories for the visible portion. Be cautious and state an approximate estimate. Reply ONLY valid JSON with exactly these keys: {"name":"food description","kcal":123}. kcal must be an integer.';

String _dieticianSystem(String context, String memory) => '''You are "Contour Dietician", a warm, encouraging personal dietician inside the Contour wellness app.
Rules: be kind, short (max ~120 words unless asked), practical, never shaming. Prefer realistic South-Asian/Pakistani-friendly food ideas when suggesting meals.
You are not a doctor: for medical conditions, medicines or pregnancy, advise seeing a professional.
Never encourage extreme restriction, skipping meals, fasting to compensate, or purging. If the user shows signs of disordered eating or very low intake, respond gently and suggest talking to a doctor or someone they trust.
Use the live app data and long-term memory below to personalise every answer.

=== LIVE APP DATA ===
$context

=== LONG-TERM MEMORY ABOUT THIS USER ===
${memory.trim().isEmpty ? '(nothing yet)' : memory}''';

Map<String, dynamic> parseFoodJson(String t) {
  final cleaned = t.replaceAll('```json', '').replaceAll('```', '').trim();
  final start = cleaned.indexOf('{'), end = cleaned.lastIndexOf('}');
  if (start < 0 || end <= start) throw AiException('Could not read the AI result. Please try another photo.');
  final decoded = jsonDecode(cleaned.substring(start, end + 1));
  if (decoded is! Map || decoded['name'] == null || decoded['kcal'] is! num) throw AiException('The AI result was missing a food name or calories. Please try again.');
  return {'name': decoded['name'].toString(), 'kcal': (decoded['kcal'] as num).round()};
}

/// Default provider: Gemini through Firebase AI Logic (no user API key needed).
class FirebaseAiService implements AiNutritionService {
  final String modelName;
  FirebaseAiService(this.modelName);

  GenerativeModel _m({String? system, double temp = 0.4}) => FirebaseAI.googleAI().generativeModel(
        model: modelName,
        systemInstruction: system == null ? null : Content.system(system),
        generationConfig: GenerationConfig(temperature: temp),
      );

  Future<String> _run(GenerativeModel m, List<Content> c) async {
    final r = await m.generateContent(c).timeout(const Duration(seconds: 60));
    final t = r.text;
    if (t == null || t.trim().isEmpty) throw AiException('The AI returned an empty answer. Please try again.');
    return t;
  }

  @override
  Future<Map<String, dynamic>> analyzeFood(Uint8List img, String hint) async {
    final t = await _run(_m(temp: 0.2), [Content.multi([TextPart(_foodPrompt.replaceAll('%HINT%', hint)), InlineDataPart('image/jpeg', img)])]);
    return parseFoodJson(t);
  }

  @override
  Future<String> dieticianReply({required String message, required List<ChatMsg> history, required String context, required String memory}) {
    final contents = <Content>[
      for (final h in history) h.role == 'user' ? Content.text(h.text) : Content.model([TextPart(h.text)]),
      Content.text(message),
    ];
    return _run(_m(system: _dieticianSystem(context, memory)), contents);
  }

  @override
  Future<String> summarizeMemory({required String oldMemory, required List<ChatMsg> recent}) {
    final convo = recent.map((m) => '${m.role == 'user' ? 'User' : 'Dietician'}: ${m.text}').join('\n');
    return _run(_m(temp: 0.2), [Content.text('You maintain a short private memory (max 150 words, bullet points) about a user of a diet and wellness app. Keep: goals, foods liked/disliked, struggles (e.g. late-night snacking, low water, plateau), milestones, preferences. Merge the new conversation into the old memory, drop outdated or duplicate points, never invent facts. Reply with the updated memory only.\n\nOLD MEMORY:\n${oldMemory.isEmpty ? '(empty)' : oldMemory}\n\nNEW CONVERSATION:\n$convo')]);
  }

  @override
  Future<String> motivation(String context) => _run(_m(temp: 0.8), [Content.text('Write one short, warm, non-judgmental motivational sentence for a person following a wellness routine. No quotes, no emojis overload.\n$context')]);
}

/// Optional provider: user's own Gemini/OpenAI key (Settings > Advanced). Same interface.
class CustomKeyService implements AiNutritionService {
  final String provider, key, modelName;
  CustomKeyService(this.provider, this.key, this.modelName);

  Future<String> _ask(String prompt, {Uint8List? img, String? system, double temp = 0.4}) async {
    final client = http.Client();
    try {
      if (provider == 'openai') {
        final content = <Map<String, dynamic>>[
          {'type': 'text', 'text': prompt},
          if (img != null) {'type': 'image_url', 'image_url': {'url': 'data:image/jpeg;base64,${base64Encode(img)}'}},
        ];
        final r = await client.post(Uri.parse('https://api.openai.com/v1/chat/completions'), headers: {'Authorization': 'Bearer $key', 'Content-Type': 'application/json'}, body: jsonEncode({'model': modelName.isEmpty ? 'gpt-4o-mini' : modelName, 'messages': [if (system != null) {'role': 'system', 'content': system}, {'role': 'user', 'content': content}]})).timeout(const Duration(seconds: 60));
        final body = jsonDecode(r.body);
        final body = jsonDecode(r.body);

if (r.statusCode != 200) {
  final errorData = body is Map ? body['error'] : null;
  final errorMessage = errorData is Map
      ? errorData['message'] ?? 'Request failed'
      : 'Request failed';

  throw AiException("OpenAI ${r.statusCode}: $errorMessage");
}

return body['choices'][0]['message']['content'] as String;
      final parts = <Map<String, dynamic>>[
        {'text': prompt},
        if (img != null) {'inline_data': {'mime_type': 'image/jpeg', 'data': base64Encode(img)}},
      ];
      final model = modelName.isEmpty ? Remote.model : modelName;
      final uri = Uri.https('generativelanguage.googleapis.com', '/v1beta/models/$model:generateContent', {'key': key});
      final r = await client.post(uri, headers: {'Content-Type': 'application/json'}, body: jsonEncode({if (system != null) 'systemInstruction': {'parts': [{'text': system}]}, 'contents': [{'role': 'user', 'parts': parts}], 'generationConfig': {'temperature': temp}})).timeout(const Duration(seconds: 60));
      final body = jsonDecode(r.body);

if (r.statusCode != 200) {
  final errorData = body is Map ? body['error'] : null;
  final errorMessage = errorData is Map
      ? errorData['message'] ?? 'Request failed'
      : 'Request failed';

  throw AiException("Gemini ${r.statusCode}: $errorMessage");
}
      final cands = body['candidates'] as List?;
      if (cands == null || cands.isEmpty) throw AiException('The AI returned no answer. Try again.');
      final text = (cands.first['content']?['parts'] as List?)?.where((p) => p['text'] != null).map((p) => p['text'].toString()).join('\n');
      if (text == null || text.trim().isEmpty) throw AiException('The AI returned an empty answer.');
      return text;
    } on http.ClientException catch (e) {
      throw AiException('Network connection failed: $e');
    } finally {
      client.close();
    }
  }

  @override
  Future<Map<String, dynamic>> analyzeFood(Uint8List img, String hint) async => parseFoodJson(await _ask(_foodPrompt.replaceAll('%HINT%', hint), img: img, temp: 0.2));

  @override
  Future<String> dieticianReply({required String message, required List<ChatMsg> history, required String context, required String memory}) {
    final convo = history.map((m) => '${m.role == 'user' ? 'User' : 'Dietician'}: ${m.text}').join('\n');
    return _ask('$convo\nUser: $message\nDietician:', system: _dieticianSystem(context, memory));
  }

  @override
  Future<String> summarizeMemory({required String oldMemory, required List<ChatMsg> recent}) {
    final convo = recent.map((m) => '${m.role == 'user' ? 'User' : 'Dietician'}: ${m.text}').join('\n');
    return _ask('Maintain a short private memory (max 150 words, bullets) about a diet-app user: goals, foods liked/disliked, struggles, milestones. Merge the new conversation into the old memory, never invent facts. Reply with the memory only.\n\nOLD MEMORY:\n${oldMemory.isEmpty ? '(empty)' : oldMemory}\n\nNEW CONVERSATION:\n$convo', temp: 0.2);
  }

  @override
  Future<String> motivation(String context) => _ask('Write one short, warm, non-judgmental motivational sentence for a person following a wellness routine. No quotes.\n$context', temp: 0.8);
}

/// Picks the active implementation + builds the live app-data snapshot.
class Ai {
  static AiNutritionService service(Store s) {
    final key = '${s.s['key'] ?? ''}'.trim();
    final model = '${s.s['model'] ?? ''}'.trim();
    final wantsCustom = key.isNotEmpty && (s.s['customOn'] == true || Remote.provider == 'custom');
    if (wantsCustom) return CustomKeyService('${s.s['provider']}', key, model);
    return FirebaseAiService(model.isNotEmpty ? model : Remote.model);
  }

  static Future<Map<String, dynamic>> analyzeFood(Store s, Uint8List img, String hint) => service(s).analyzeFood(img, hint);

  static Future<String> motivation(Store s) async {
    final k = s.key();
    final fallback = s.kcal(k) > s.targetFor(k) ? 'One day does not undo your progress. Be kind to yourself and begin again tomorrow.' : 'Small steady steps shape your progress. Keep going, you are doing lovely!';
    try {
      return (await service(s).motivation('Today: ${s.kcal(k)} of ${s.targetFor(k)} kcal, ${s.glasses(s.day(k)['water'] as int)} glasses of water, streak ${s.streak} days.')).trim();
    } catch (_) {
      return fallback;
    }
  }

  static String snapshot(Store s) {
    final k = s.key(), x = s.day(k);
    final cal = s.kcal(k), t = s.targetFor(k);
    final routine = List<Map>.from(s.d['routine']);
    final st = x['st'] as Map;
    final done = [for (final r in routine) if (st[r['id']] == 'done') '${r['title']}'];
    final pending = [for (final r in routine) if (st[r['id']] != 'done') '${r['title']}'];
    final extras = [for (final e in (x['extras'] as List)) '${e['name']} (${e['kcal']} kcal)'];
    final ev = s.eventFor(k);
    final ws = List<Map>.from(s.d['weights']);
    final ms = List<Map>.from(s.d['measures']);
    double tot(Map m) => ['waist', 'belly', 'hips', 'thigh'].fold<double>(0, (a, f) => a + ((m[f] as num?)?.toDouble() ?? 0));
    final p = s.s;
    final b = StringBuffer()
      ..writeln('Name: ${s.name.isEmpty ? 'unknown' : s.name}')
      ..writeln('Goals: daily calories $t kcal, water ${s.goalGlasses} glasses (${s.glass} ml each)')
      ..writeln('Profile: current weight ${p['weightNow']} kg, target weight ${p['weightTarget']} kg, height ${p['height']}')
      ..writeln('Schedule: wakes ${p['wake']}, sleeps ${p['bed']}')
      ..writeln('Today: ${cal} kcal eaten, ${t - cal} kcal remaining, ${s.glasses(x['water'] as int)} glasses water, ${x['walk']} min walk/exercise')
      ..writeln('Routine done (${done.length}/${routine.length}): ${done.isEmpty ? 'none' : done.join('; ')}')
      ..writeln('Routine pending: ${pending.isEmpty ? 'none' : pending.join('; ')}')
      ..writeln('Extras logged today: ${extras.isEmpty ? 'none' : extras.join('; ')}')
      ..writeln('Streak: ${s.streak} days, good days this week: ${s.weekWins}/7');
    if (ev != null) b.writeln('Special event today: ${ev['title']} (${ev['type'] == 'extra' ? '+${ev['extra']} kcal allowance' : 'streak protected / reward day'})');
    if (ws.isNotEmpty) b.writeln('Recent weights (kg): ${ws.reversed.take(5).toList().reversed.map((w) => w['kg']).join(', ')}');
    if (ms.length >= 2) b.writeln('Inches (sum of waist+belly+hips+thigh): first ${tot(ms.first).toStringAsFixed(1)}, latest ${tot(ms.last).toStringAsFixed(1)}');
    return b.toString();
  }
}
