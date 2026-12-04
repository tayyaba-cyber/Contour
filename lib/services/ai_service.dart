
import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_ai/firebase_ai.dart';
import 'package:http/http.dart' as http;

import '../models/store.dart';
import 'remote.dart';

// ============================================================
// AI EXCEPTIONS
// ============================================================

class AiException implements Exception {
  final String message;

  AiException(this.message);

  @override
  String toString() => message;
}

// Safely extract API error messages.
String _apiErrorMessage(dynamic body) {
  if (body is Map) {
    final error = body['error'];

    if (error is Map) {
      final message = error['message'];

      if (message != null && message.toString().trim().isNotEmpty) {
        return message.toString();
      }
    }
  }

  return 'Request failed';
}

// ============================================================
// CHAT MESSAGE MODEL
// ============================================================

class ChatMsg {
  final String role;
  final String text;

  ChatMsg(this.role, this.text);

  Map<String, dynamic> toJson() => {
        'r': role,
        't': text,
      };

  static ChatMsg fromJson(Map m) {
    return ChatMsg('${m['r']}', '${m['t']}');
  }
}

// ============================================================
// FRIENDLY ERROR MESSAGES
// ============================================================

String friendlyAiError(Object e) {
  if (e is AiException) return e.message;

  final s = e.toString().toLowerCase();

  if (s.contains('quota') ||
      s.contains('429') ||
      s.contains('resource_exhausted') ||
      s.contains('rate limit') ||
      s.contains('too many requests')) {
    return 'The AI is taking a short break (free usage limit reached). Please try again in a few minutes ♡';
  }

  if (s.contains('socketexception') ||
      s.contains('host lookup') ||
      s.contains('network') ||
      s.contains('timeout') ||
      s.contains('timed out')) {
    return 'I can\'t reach the AI right now. Please check your internet connection and try again.';
  }

  if (s.contains('403') ||
      s.contains('permission') ||
      s.contains('app check') ||
      s.contains('api not enabled') ||
      s.contains('not enabled')) {
    return 'AI access is not switched on for this app yet. (Owner: enable Firebase AI Logic - see the setup guide.)';
  }

  return 'Something went wrong with the AI. Please try again in a moment.';
}

// ============================================================
// AI CHAT INTERFACE
// ============================================================

abstract class AiNutritionService {
  Future<Map<String, dynamic>> analyzeFood(
    Uint8List img,
    String hint,
  );

  Future<String> dieticianReply({
    required String message,
    required List<ChatMsg> history,
    required String context,
    required String memory,
  });

  Future<String> summarizeMemory({
    required String oldMemory,
    required List<ChatMsg> recent,
  });

  Future<String> motivation(String context);
}

// ============================================================
// FOOD ANALYSIS PROMPT
// ============================================================

const _foodPrompt =
    'Identify the food in this image (optional user hint: "%HINT%") and estimate calories for the visible portion. Be cautious and state an approximate estimate. Reply ONLY valid JSON with exactly these keys: {"name":"food description","kcal":123}. kcal must be an integer.';

// ============================================================
// DIETICIAN SYSTEM PROMPT
// ============================================================

String _dieticianSystem(String context, String memory) {
  return '''
You are "Contour Dietician", a warm, encouraging personal dietician inside the Contour wellness app.

Rules:
- Be kind, short (max ~120 words unless asked), practical, never shaming.
- Prefer realistic South-Asian/Pakistani-friendly food ideas when suggesting meals.
- You are not a doctor: for medical conditions, medicines or pregnancy, advise seeing a professional.
- Never encourage extreme restriction, skipping meals, fasting to compensate, or purging.
- If the user shows signs of disordered eating or very low intake, respond gently and suggest talking to a doctor or someone they trust.
- Use the live app data and long-term memory below to personalise every answer.

=== LIVE APP DATA ===
$context

=== LONG-TERM MEMORY ABOUT THIS USER ===
${memory.trim().isEmpty ? '(nothing yet)' : memory}
''';
}

// ============================================================
// FOOD JSON PARSER
// ============================================================

Map<String, dynamic> parseFoodJson(String t) {
  final cleaned = t
      .replaceAll('```json', '')
      .replaceAll('```', '')
      .trim();

  final start = cleaned.indexOf('{');
  final end = cleaned.lastIndexOf('}');

  if (start < 0 || end <= start) {
    throw AiException(
      'Could not read the AI result. Please try another photo.',
    );
  }

  final decoded = jsonDecode(cleaned.substring(start, end + 1));

  if (decoded is! Map ||
      decoded['name'] == null ||
      decoded['kcal'] is! num) {
    throw AiException(
      'The AI result was missing a food name or calories. Please try again.',
    );
  }

  return {
    'name': decoded['name'].toString(),
    'kcal': (decoded['kcal'] as num).round(),
  };
}

// ============================================================
// FIREBASE GEMINI SERVICE
// ============================================================

class FirebaseAiService implements AiNutritionService {
  final String modelName;

  FirebaseAiService(this.modelName);

  GenerativeModel _m({
    String? system,
    double temp = 0.4,
  }) {
    return FirebaseAI.googleAI().generativeModel(
      model: modelName,
      systemInstruction:
          system == null ? null : Content.system(system),
      generationConfig: GenerationConfig(
        temperature: temp,
      ),
    );
  }

  Future<String> _run(
    GenerativeModel model,
    List<Content> contents,
  ) async {
    final result = await model
        .generateContent(contents)
        .timeout(const Duration(seconds: 60));

    final answer = result.text;

    if (answer == null || answer.trim().isEmpty) {
      throw AiException(
        'The AI returned an empty answer. Please try again.',
      );
    }

    return answer;
  }

  @override
  Future<Map<String, dynamic>> analyzeFood(
    Uint8List img,
    String hint,
  ) async {
    final prompt = _foodPrompt.replaceAll('%HINT%', hint);

    final answer = await _run(
      _m(temp: 0.2),
      [
        Content.multi([
          TextPart(prompt),
          InlineDataPart('image/jpeg', img),
        ]),
      ],
    );

    return parseFoodJson(answer);
  }

  @override
  Future<String> dieticianReply({
    required String message,
    required List<ChatMsg> history,
    required String context,
    required String memory,
  }) {
    final contents = <Content>[
      for (final h in history)
        if (h.role == 'user')
          Content.text(h.text)
        else
          Content.model([TextPart(h.text)]),
      Content.text(message),
    ];

    return _run(
      _m(system: _dieticianSystem(context, memory)),
      contents,
    );
  }

  @override
  Future<String> summarizeMemory({
    required String oldMemory,
    required List<ChatMsg> recent,
  }) {
    final convo = recent
        .map((m) =>
            '${m.role == 'user' ? 'User' : 'Dietician'}: ${m.text}')
        .join('\n');

    final prompt = '''
You maintain a short private memory (max 150 words, bullet points) about a user of a diet and wellness app.

Keep:
- Goals
- Foods liked/disliked
- Struggles (e.g. late-night snacking, low water, plateau)
- Milestones
- Preferences

Merge the new conversation into the old memory.
Drop outdated or duplicate points.
Never invent facts.
Reply with the updated memory only.

OLD MEMORY:
${oldMemory.isEmpty ? '(empty)' : oldMemory}

NEW CONVERSATION:
$convo
''';

    return _run(
      _m(temp: 0.2),
      [Content.text(prompt)],
    );
  }

  @override
  Future<String> motivation(String context) {
    return _run(
      _m(temp: 0.8),
      [
        Content.text(
          'Write one short, warm, non-judgmental motivational sentence for a person following a wellness routine. No quotes, no emojis overload.\n$context',
        ),
      ],
    );
  }
}

// ============================================================
// CUSTOM OPENAI / GEMINI API SERVICE
// ============================================================

class CustomKeyService implements AiNutritionService {
  final String provider;
  final String key;
  final String modelName;

  CustomKeyService(
    this.provider,
    this.key,
    this.modelName,
  );

  Future<String> _ask(
    String prompt, {
    Uint8List? img,
    String? system,
    double temp = 0.4,
  }) async {
    final client = http.Client();

    try {
      // ------------------------------------------------------
      // OPENAI API
      // ------------------------------------------------------

      if (provider == 'openai') {
        final content = <Map<String, dynamic>>[
          {
            'type': 'text',
            'text': prompt,
          },
          if (img != null)
            {
              'type': 'image_url',
              'image_url': {
                'url': 'data:image/jpeg;base64,${base64Encode(img)}',
              },
            },
        ];

        final response = await client
            .post(
              Uri.parse(
                'https://api.openai.com/v1/chat/completions',
              ),
              headers: {
                'Authorization': 'Bearer $key',
                'Content-Type': 'application/json',
              },
              body: jsonEncode({
                'model': modelName.isEmpty
                    ? 'gpt-4o-mini'
                    : modelName,
                'messages': [
                  if (system != null)
                    {
                      'role': 'system',
                      'content': system,
                    },
                  {
                    'role': 'user',
                    'content': content,
                  },
                ],
                'temperature': temp,
              }),
            )
            .timeout(const Duration(seconds: 60));

        final decoded = jsonDecode(response.body);

        if (response.statusCode != 200) {
          throw AiException(
            'OpenAI ${response.statusCode}: ${_apiErrorMessage(decoded)}',
          );
        }

        if (decoded is! Map) {
          throw AiException('Invalid OpenAI response.');
        }

        final choices = decoded['choices'];

        if (choices is! List || choices.isEmpty) {
          throw AiException('OpenAI returned no answer.');
        }

        final firstChoice = choices.first;

        if (firstChoice is! Map) {
          throw AiException('Invalid OpenAI response.');
        }

        final messageData = firstChoice['message'];

        if (messageData is! Map) {
          throw AiException('OpenAI returned no message.');
        }

        final answer = messageData['content'];

        if (answer is! String || answer.trim().isEmpty) {
          throw AiException('OpenAI returned an empty answer.');
        }

        return answer;
      }

      // ------------------------------------------------------
      // GEMINI API
      // ------------------------------------------------------

      final parts = <Map<String, dynamic>>[
        {
          'text': prompt,
        },
        if (img != null)
          {
            'inline_data': {
              'mime_type': 'image/jpeg',
              'data': base64Encode(img),
            },
          },
      ];

      final model = modelName.isEmpty
          ? Remote.model
          : modelName;

      final uri = Uri.https(
        'generativelanguage.googleapis.com',
        '/v1beta/models/$model:generateContent',
        {
          'key': key,
        },
      );

      final response = await client
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              if (system != null)
                'systemInstruction': {
                  'parts': [
                    {'text': system},
                  ],
                },
              'contents': [
                {
                  'role': 'user',
                  'parts': parts,
                },
              ],
              'generationConfig': {
                'temperature': temp,
              },
            }),
          )
          .timeout(const Duration(seconds: 60));

      final decoded = jsonDecode(response.body);

      if (response.statusCode != 200) {
        throw AiException(
          'Gemini ${response.statusCode}: ${_apiErrorMessage(decoded)}',
        );
      }

      if (decoded is! Map) {
        throw AiException('Invalid Gemini response.');
      }

      final candidates = decoded['candidates'];

      if (candidates is! List || candidates.isEmpty) {
        throw AiException('The AI returned no answer. Try again.');
      }

      final firstCandidate = candidates.first;

      if (firstCandidate is! Map) {
        throw AiException('Invalid Gemini response.');
      }

      final candidateContent = firstCandidate['content'];

      if (candidateContent is! Map) {
        throw AiException('Gemini returned no content.');
      }

      final responseParts = candidateContent['parts'];

      if (responseParts is! List) {
        throw AiException('Gemini returned no text.');
      }

      final answer = responseParts
          .where(
            (part) => part is Map && part['text'] != null,
          )
          .map((part) => part['text'].toString())
          .join('\n');

      if (answer.trim().isEmpty) {
        throw AiException('The AI returned an empty answer.');
      }

      return answer;
    } on http.ClientException catch (e) {
      throw AiException('Network connection failed: $e');
    } finally {
      client.close();
    }
  }

  @override
  Future<Map<String, dynamic>> analyzeFood(
    Uint8List img,
    String hint,
  ) async {
    final prompt = _foodPrompt.replaceAll('%HINT%', hint);

    final answer = await _ask(
      prompt,
      img: img,
      temp: 0.2,
    );

    return parseFoodJson(answer);
  }

  @override
  Future<String> dieticianReply({
    required String message,
    required List<ChatMsg> history,
    required String context,
    required String memory,
  }) {
    final convo = history
        .map((m) =>
            '${m.role == 'user' ? 'User' : 'Dietician'}: ${m.text}')
        .join('\n');

    return _ask(
      '$convo\nUser: $message\nDietician:',
      system: _dieticianSystem(context, memory),
    );
  }

  @override
  Future<String> summarizeMemory({
    required String oldMemory,
    required List<ChatMsg> recent,
  }) {
    final convo = recent
        .map((m) =>
            '${m.role == 'user' ? 'User' : 'Dietician'}: ${m.text}')
        .join('\n');

    final prompt = '''
Maintain a short private memory (max 150 words, bullets) about a diet-app user.

Include:
- Goals
- Foods liked/disliked
- Struggles
- Milestones

Merge the new conversation into the old memory.
Never invent facts.
Reply with the memory only.

OLD MEMORY:
${oldMemory.isEmpty ? '(empty)' : oldMemory}

NEW CONVERSATION:
$convo
''';

    return _ask(
      prompt,
      temp: 0.2,
    );
  }

  @override
  Future<String> motivation(String context) {
    return _ask(
      'Write one short, warm, non-judgmental motivational sentence for a person following a wellness routine. No quotes.\n$context',
      temp: 0.8,
    );
  }
}

// ============================================================
// AI SERVICE SELECTOR
// ============================================================

class Ai {
  static AiNutritionService service(Store s) {
    final key = '${s.s['key'] ?? ''}'.trim();
    final model = '${s.s['model'] ?? ''}'.trim();

    final wantsCustom = key.isNotEmpty &&
        (s.s['customOn'] == true ||
            Remote.provider == 'custom');

    if (wantsCustom) {
      return CustomKeyService(
        '${s.s['provider']}',
        key,
        model,
      );
    }

    return FirebaseAiService(
      model.isNotEmpty ? model : Remote.model,
    );
  }

  static Future<Map<String, dynamic>> analyzeFood(
    Store s,
    Uint8List img,
    String hint,
  ) {
    return service(s).analyzeFood(img, hint);
  }

  // ----------------------------------------------------------
  // MOTIVATION
  // ----------------------------------------------------------

  static Future<String> motivation(Store s) async {
    final k = s.key();

    final fallback = s.kcal(k) > s.targetFor(k)
        ? 'One day does not undo your progress. Be kind to yourself and begin again tomorrow.'
        : 'Small steady steps shape your progress. Keep going, you are doing lovely!';

    try {
      return (await service(s).motivation(
        'Today: ${s.kcal(k)} of ${s.targetFor(k)} kcal, '
        '${s.glasses(s.day(k)['water'] as int)} glasses of water, '
        'streak ${s.streak} days.',
      )).trim();
    } catch (_) {
      return fallback;
    }
  }

  // ----------------------------------------------------------
  // LIVE APP DATA SNAPSHOT
  // ----------------------------------------------------------

  static String snapshot(Store s) {
    final k = s.key();
    final x = s.day(k);

    final cal = s.kcal(k);
    final target = s.targetFor(k);

    final routine = List<Map>.from(s.d['routine']);
    final st = x['st'] as Map;

    final done = [
      for (final r in routine)
        if (st[r['id']] == 'done') '${r['title']}',
    ];

    final pending = [
      for (final r in routine)
        if (st[r['id']] != 'done') '${r['title']}',
    ];

    final extras = [
      for (final e in (x['extras'] as List))
        '${e['name']} (${e['kcal']} kcal)',
    ];

    final ev = s.eventFor(k);

    final weights = List<Map>.from(s.d['weights']);
    final measures = List<Map>.from(s.d['measures']);

    double totalMeasurements(Map m) {
      return [
        'waist',
        'belly',
        'hips',
        'thigh',
      ].fold<double>(
        0,
        (a, f) =>
            a + ((m[f] as num?)?.toDouble() ?? 0),
      );
    }

    final profile = s.s;

    final b = StringBuffer()
      ..writeln(
        'Name: ${s.name.isEmpty ? 'unknown' : s.name}',
      )
      ..writeln(
        'Goals: daily calories $target kcal, water ${s.goalGlasses} glasses (${s.glass} ml each)',
      )
      ..writeln(
        'Profile: current weight ${profile['weightNow']} kg, target weight ${profile['weightTarget']} kg, height ${profile['height']}',
      )
      ..writeln(
        'Schedule: wakes ${profile['wake']}, sleeps ${profile['bed']}',
      )
      ..writeln(
        'Today: $cal kcal eaten, ${target - cal} kcal remaining, ${s.glasses(x['water'] as int)} glasses water, ${x['walk']} min walk/exercise',
      )
      ..writeln(
        'Routine done (${done.length}/${routine.length}): ${done.isEmpty ? 'none' : done.join('; ')}',
      )
      ..writeln(
        'Routine pending: ${pending.isEmpty ? 'none' : pending.join('; ')}',
      )
      ..writeln(
        'Extras logged today: ${extras.isEmpty ? 'none' : extras.join('; ')}',
      )
      ..writeln(
        'Streak: ${s.streak} days, good days this week: ${s.weekWins}/7',
      );

    if (ev != null) {
      b.writeln(
        'Special event today: ${ev['title']} (${ev['type'] == 'extra' ? '+${ev['extra']} kcal allowance' : 'streak protected / reward day'})',
      );
    }

    if (weights.isNotEmpty) {
      b.writeln(
        'Recent weights (kg): ${weights.reversed.take(5).toList().reversed.map((w) => w['kg']).join(', ')}',
      );
    }

    if (measures.length >= 2) {
      b.writeln(
        'Inches (sum of waist+belly+hips+thigh): first ${totalMeasurements(measures.first).toStringAsFixed(1)}, latest ${totalMeasurements(measures.last).toStringAsFixed(1)}',
      );
    }

    return b.toString();
  }
}
