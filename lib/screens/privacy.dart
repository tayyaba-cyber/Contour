import 'package:flutter/material.dart';
import '../widgets/common.dart';

class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});
  static const _items = [
    ['What we store', 'Your display name, email, goals, daily logs (calories, water, walks, routines, extras), body measurements, weights, special events, theme choices and your AI Dietician memory. This is saved to your private account in Google Firebase (Authentication + Cloud Firestore) so it comes back if you reinstall the app or change phones.'],
    ['Who can see it', 'Only you. Security rules allow each signed-in user to read and write only their own data. The app owner can see a registration list (name, email, goals, sign-up date) used to manage the app, but not your daily logs.'],
    ['Food photos', 'When you scan a meal, the photo is sent securely to Google’s Gemini AI through Firebase AI Logic to estimate calories. Photos are not stored in your account and not saved by Contour.'],
    ['AI chat & memory', 'Your messages to the AI Dietician, plus a short summary of your goals, preferences and struggles, are stored in your account so the assistant remembers you next time. Your current app data (calories, water, routine) is shared with the AI with each message so its advice is personal.'],
    ['Not medical advice', 'Contour and its AI give general wellness guidance only. They are not a doctor. Please speak to a healthcare professional about medical conditions or before making big diet changes.'],
    ['Your control', 'You can edit or delete any entry in the app. To delete your account and data completely, contact the app owner by email.'],
    ['Optional custom AI provider', 'If you add your own API key in Settings > Advanced, your requests go directly to that provider using your key, under their terms. The key stays on your phone.'],
  ];
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Privacy Policy')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          for (final i in _items) Padding(padding: const EdgeInsets.only(bottom: 10), child: GlassCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(i[0], style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)), const SizedBox(height: 5), Text(i[1], style: const TextStyle(fontSize: 12, height: 1.4))]))),
        ]),
      );
}
