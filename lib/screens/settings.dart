import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../main.dart';
import '../models/store.dart';
import '../services/sheet_logger.dart';
import '../widgets/common.dart';
import 'privacy.dart';
import 'routine.dart';

class SettingsScreen extends StatefulWidget { const SettingsScreen({super.key}); @override State<SettingsScreen> createState() => _S(); }
class _S extends State<SettingsScreen> {
  late final name = TextEditingController(text: '${store.s['name']}');
  late final wNow = TextEditingController(text: '${store.s['weightNow']}');
  late final wTarget = TextEditingController(text: '${store.s['weightTarget']}');
  late final height = TextEditingController(text: '${store.s['height']}');
  late final target = TextEditingController(text: '${store.s['target']}');
  late final glass = TextEditingController(text: '${store.glass}');
  late final glasses = TextEditingController(text: '${store.goalGlasses}');
  late final wake = TextEditingController(text: '${store.s['wake']}');
  late final bed = TextEditingController(text: '${store.s['bed']}');
  late final key = TextEditingController(text: '${store.s['key']}');
  late final model = TextEditingController(text: '${store.s['model']}');

  @override
  void dispose() { for (final c in [name, wNow, wTarget, height, target, glass, glasses, wake, bed, key, model]) { c.dispose(); } super.dispose(); }

  void _set(String k, dynamic v) { store.s[k] = v; store.save(); }
  Widget _tf(TextEditingController c, String label, IconData i, {bool num = false, String? hint}) => Padding(padding: const EdgeInsets.only(bottom: 10), child: TextField(controller: c, keyboardType: num ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text, decoration: InputDecoration(labelText: label, hintText: hint, prefixIcon: Icon(i))));
  Widget _sw(String label, String k, {bool enabled = true}) => SwitchListTile(contentPadding: EdgeInsets.zero, activeColor: pink, title: Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)), value: store.s[k] == true, onChanged: enabled ? (v) => _set(k, v) : null);

  void _save() {
    final gl = (int.tryParse(glass.text) ?? store.glass).clamp(50, 1000).toInt();
    final gs = (int.tryParse(glasses.text) ?? store.goalGlasses).clamp(1, 60).toInt();
    store.s['name'] = name.text.trim();
    store.s['weightNow'] = wNow.text.trim();
    store.s['weightTarget'] = wTarget.text.trim();
    store.s['height'] = height.text.trim();
    store.s['target'] = int.tryParse(target.text) ?? store.target;
    store.s['glass'] = gl;
    store.s['water'] = gl * gs;
    store.s['wake'] = wake.text.trim().isEmpty ? '11:00' : wake.text.trim();
    store.s['bed'] = bed.text.trim().isEmpty ? '03:00' : bed.text.trim();
    store.s['key'] = key.text.trim();
    store.s['model'] = model.text.trim();
    store.save();
    final u = FirebaseAuth.instance.currentUser;
    if (u != null) {
      u.updateDisplayName(store.name).catchError((_) {});
      SheetLogger.log({'type': 'profile', 'timestamp': DateTime.now().toIso8601String(), 'uid': u.uid, 'name': store.name, 'email': u.email ?? '', 'calorieGoal': store.target, 'waterGoal': '${store.goalGlasses} glasses (${store.waterGoal} ml)', 'method': 'Profile update'});
    }
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Your settings have been saved ♡')));
  }

  Future<void> _event([Map? e]) async {
    final title = TextEditingController(text: e == null ? '' : '${e['title']}'), extra = TextEditingController(text: e == null ? '300' : '${e['extra']}');
    var date = e == null ? DateTime.now() : DateTime.parse('${e['date']}');
    var type = e == null ? 'extra' : '${e['type']}';
    final ok = await showDialog<bool>(context: context, builder: (c) => StatefulBuilder(builder: (c, setD) => AlertDialog(
      backgroundColor: isDark(c) ? const Color(0xFF2B2231) : const Color(0xFFFFF8FC), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
      title: Text(e == null ? 'Special event' : 'Edit event', style: TextStyle(color: ink, fontWeight: FontWeight.w700)),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: title, decoration: const InputDecoration(labelText: 'Title (Birthday, Eid, Wedding…)')), const SizedBox(height: 10),
        OutlinedButton.icon(icon: const Icon(Icons.event), label: Text(DateFormat('EEE, d MMM yyyy').format(date)), onPressed: () async { final p = await showDatePicker(context: c, initialDate: date, firstDate: DateTime(2020), lastDate: DateTime(2100)); if (p != null) setD(() => date = p); }), const SizedBox(height: 10),
        SegmentedButton<String>(showSelectedIcon: false, segments: const [ButtonSegment(value: 'extra', label: Text('Extra kcal')), ButtonSegment(value: 'protect', label: Text('Protect streak'))], selected: {type}, onSelectionChanged: (s) => setD(() => type = s.first)),
        if (type == 'extra') Padding(padding: const EdgeInsets.only(top: 10), child: TextField(controller: extra, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Extra calorie allowance (kcal)'))),
      ])),
      actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Save'))])));
    if (ok != true || title.text.trim().isEmpty) return;
    store.upsertEvent(e?['id'], title.text.trim(), DateFormat('yyyy-MM-dd').format(date), type, int.tryParse(extra.text.trim()) ?? 0);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: store, builder: (_, __) {
    final user = FirebaseAuth.instance.currentUser;
    final events = List<Map>.from(store.d['events']);
    final all = store.s['nAll'] == true;
    return ListView(padding: const EdgeInsets.fromLTRB(15, 5, 15, 25), children: [
      Text('Your space ♡', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)), const Text('Make Contour feel like yours.', style: TextStyle(color: muted)), const SizedBox(height: 15),
      GlassCard(tint: const Color(0xFFF3E9FF), child: Row(children: [CircleAvatar(radius: 29, backgroundColor: pink.withOpacity(.15), child: Icon(Icons.person_rounded, color: pink, size: 30)), const SizedBox(width: 13), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(store.name.isEmpty ? 'Contour' : store.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)), Text(user?.email ?? '', style: const TextStyle(color: muted, fontSize: 11))])), Icon(Icons.auto_awesome, color: violet)])),
      sectionTitle('Account info', subtitle: 'Your personal stats'),
      GlassCard(child: Column(children: [
        _tf(name, 'Display name', Icons.person_outline),
        Padding(padding: const EdgeInsets.only(bottom: 10), child: TextField(enabled: false, controller: TextEditingController(text: user?.email ?? ''), decoration: const InputDecoration(labelText: 'Email (cannot be changed)', prefixIcon: Icon(Icons.mail_outline)))),
        Row(children: [Expanded(child: _tf(wNow, 'Weight (kg)', Icons.monitor_weight_outlined, num: true)), const SizedBox(width: 10), Expanded(child: _tf(wTarget, 'Target (kg)', Icons.flag_outlined, num: true))]),
        _tf(height, 'Height', Icons.height, hint: 'e.g. 160 cm'),
      ])),
      sectionTitle('Daily goals', subtitle: 'Adjust your personal targets'),
      GlassCard(child: Column(children: [
        _tf(target, 'Daily calorie target (kcal)', Icons.local_fire_department, num: true),
        Row(children: [Expanded(child: _tf(glasses, 'Water goal (glasses)', Icons.water_drop, num: true)), const SizedBox(width: 10), Expanded(child: _tf(glass, 'Glass size (ml)', Icons.local_drink_outlined, num: true))]),
        const Align(alignment: Alignment.centerLeft, child: Text('Water goal = glasses × glass size. Home shows water in glasses.', style: TextStyle(fontSize: 10, color: muted))),
      ])),
      sectionTitle('Your routine', subtitle: 'Wake-up and sleep times'),
      GlassCard(child: Column(children: [Row(children: [Expanded(child: TextField(controller: wake, decoration: const InputDecoration(labelText: 'Wake-up time', hintText: '11:00'))), const SizedBox(width: 10), Expanded(child: TextField(controller: bed, decoration: const InputDecoration(labelText: 'Bedtime', hintText: '03:00')))]), const SizedBox(height: 10), ListTile(contentPadding: EdgeInsets.zero, leading: Icon(Icons.calendar_month, color: pink), title: const Text('Manage daily timeline'), subtitle: const Text('Add, edit and remove routine activities'), trailing: const Icon(Icons.chevron_right), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RoutineScreen())))])),
      sectionTitle('Theme', subtitle: 'Pastel Rose / Lavender is the default'),
      GlassCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SegmentedButton<String>(showSelectedIcon: false, segments: const [ButtonSegment(value: 'light', label: Text('Light'), icon: Icon(Icons.light_mode_outlined)), ButtonSegment(value: 'dark', label: Text('Dark'), icon: Icon(Icons.dark_mode_outlined))], selected: {'${store.s['theme']}'}, onSelectionChanged: (v) => _set('theme', v.first)),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [for (final a in accentPresets) ChoiceChip(avatar: CircleAvatar(backgroundColor: a.primary, radius: 8), label: Text(a.name, style: const TextStyle(fontSize: 11)), selected: store.s['accent'] == a.id, onSelected: (_) => _set('accent', a.id))]),
      ])),
      sectionTitle('Special events', subtitle: 'Birthdays, Eid, cheat days…', trailing: TextButton.icon(onPressed: _event, icon: const Icon(Icons.add, size: 18), label: const Text('Add'))),
      if (events.isEmpty) const GlassCard(child: Text('No special events yet. Add a date to get extra calories or protect your streak.', style: TextStyle(color: muted, fontSize: 12)))
      else for (final e in events) Padding(padding: const EdgeInsets.only(bottom: 8), child: GlassCard(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), child: Row(children: [const Text('🎉', style: TextStyle(fontSize: 22)), const SizedBox(width: 10), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${e['title']}', style: const TextStyle(fontWeight: FontWeight.w600)), Text('${DateFormat('d MMM yyyy').format(DateTime.parse('${e['date']}'))} · ${e['type'] == 'extra' ? '+${e['extra']} kcal' : 'Streak protected'}', style: const TextStyle(fontSize: 11, color: muted))])), IconButton(onPressed: () => _event(e), icon: Icon(Icons.edit_outlined, color: pink, size: 20)), IconButton(onPressed: () async { if (await confirmDialog(context, 'Delete event?', '"${e['title']}" will be removed.')) store.delEvent(e['id']); }, icon: Icon(Icons.delete_outline, color: pink, size: 20))]))),
      sectionTitle('Notifications & sounds'),
      GlassCard(child: Column(children: [
        _sw('All notifications', 'nAll'),
        _sw('Water reminders (between wake-up & bedtime)', 'nWater', enabled: all),
        _sw('Daily AI motivational quote', 'nQuote', enabled: all),
        _sw('Streak protection alert (evening)', 'nStreak', enabled: all),
        DropdownButtonFormField<String>(value: '${store.s['sound']}', decoration: const InputDecoration(labelText: 'Notification sound', prefixIcon: Icon(Icons.music_note_outlined)), items: const [DropdownMenuItem(value: 'default', child: Text('Default notification sound')), DropdownMenuItem(value: 'chime', child: Text('Soft chime')), DropdownMenuItem(value: 'silent', child: Text('Silent / vibrate'))], onChanged: all ? (v) => _set('sound', v ?? 'default') : null),
      ])),
      sectionTitle('Privacy & AI'),
      GlassCard(child: Column(children: [
        ListTile(contentPadding: EdgeInsets.zero, leading: Icon(Icons.privacy_tip_outlined, color: pink), title: const Text('Privacy Policy'), subtitle: const Text('How your data, photos and AI chats are handled'), trailing: const Icon(Icons.chevron_right), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PrivacyScreen()))),
        ExpansionTile(tilePadding: EdgeInsets.zero, leading: Icon(Icons.tune, color: violet), title: const Text('Advanced / Custom AI Provider (Optional)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)), subtitle: const Text('Not needed - AI works automatically', style: TextStyle(fontSize: 10)), children: [
          _sw('Use my own API key', 'customOn'),
          DropdownButtonFormField<String>(value: '${store.s['provider']}', decoration: const InputDecoration(labelText: 'Provider'), items: const [DropdownMenuItem(value: 'gemini', child: Text('Google Gemini')), DropdownMenuItem(value: 'openai', child: Text('OpenAI'))], onChanged: (v) => _set('provider', v ?? 'gemini')),
          const SizedBox(height: 10),
          TextField(controller: key, obscureText: true, enableSuggestions: false, autocorrect: false, decoration: const InputDecoration(labelText: 'API key (optional)', prefixIcon: Icon(Icons.key_rounded))),
          const SizedBox(height: 10),
          TextField(controller: model, decoration: const InputDecoration(labelText: 'Model override (optional)', hintText: 'leave empty for default')),
          const SizedBox(height: 6),
          const Text('Your key stays on this phone and is never uploaded to the cloud backup.', style: TextStyle(fontSize: 10, color: muted)),
        ]),
      ])),
      sectionTitle('Save & account'),
      FilledButton.icon(onPressed: _save, icon: const Icon(Icons.check_rounded), label: const Text('Save settings')), const SizedBox(height: 8),
      OutlinedButton.icon(icon: const Icon(Icons.backup_outlined), label: const Text('Copy JSON backup to clipboard'), onPressed: () { Clipboard.setData(ClipboardData(text: jsonEncode({...store.d, 's': {...store.s, 'key': ''}}))); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Backup copied (API key excluded).'))); }), const SizedBox(height: 8),
      OutlinedButton.icon(icon: const Icon(Icons.logout), label: const Text('Log out'), onPressed: () async { if (await confirmDialog(context, 'Log out?', 'Your data stays safe in the cloud. Log in again any time.', yes: 'Log out')) await FirebaseAuth.instance.signOut(); }),
      const SizedBox(height: 15), const Center(child: Text('Contour · Made with ♡', style: TextStyle(color: muted, fontSize: 11))),
    ]);
  });
}
