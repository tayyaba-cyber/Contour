import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../config.dart';
import '../main.dart';
import '../services/ai_service.dart';
import '../services/notify.dart';
import '../services/remote.dart';
import '../widgets/common.dart';
import 'dietician.dart';
import 'routine.dart';

class TodayScreen extends StatefulWidget { const TodayScreen({super.key}); @override State<TodayScreen> createState() => _T(); }
class _T extends State<TodayScreen> {
  String? line;
  static const _icons = [Icons.spa_rounded, Icons.egg_alt_rounded, Icons.dinner_dining_rounded, Icons.directions_walk_rounded, Icons.grass_rounded, Icons.emoji_food_beverage_rounded];
  static const _tints = [Color(0xFFFFE4EF), Color(0xFFEDE4FF), Color(0xFFFFEBDD), Color(0xFFDDF5EC), Color(0xFFE2EEFF), Color(0xFFFFF3C9)];
  @override void initState() { super.initState(); _line(); }
  Future<void> _line() async { final t = await Ai.motivation(store); Notify.lastQuote = t; if (mounted) setState(() => line = t); }
  Future<void> _form([Map? r]) async { final v = await promptFields(context, r == null ? 'Add routine item' : 'Edit routine item', ['Title', 'Calories', 'Time (HH:mm, 24h)'], r == null ? null : ['${r['title']}', '${r['kcal']}', '${r['h']}:${(r['m'] as int).toString().padLeft(2, '0')}']); if (v == null || v[0].isEmpty) return; final t = v[2].split(':'); store.upsertRoutine(r?['id'], v[0], int.tryParse(v[1]) ?? 0, int.tryParse(t[0]) ?? 12, t.length > 1 ? int.tryParse(t[1]) ?? 0 : 0); }
  void _menu(Map r) => showModalBottomSheet(context: context, backgroundColor: isDark(context) ? const Color(0xFF2B2231) : const Color(0xFFFFF8FC), shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(25))), builder: (_) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [ListTile(leading: Icon(Icons.edit, color: pink), title: const Text('Edit item'), onTap: () { Navigator.pop(context); _form(r); }), ListTile(leading: Icon(Icons.delete_outline, color: pink), title: const Text('Delete item'), onTap: () { Navigator.pop(context); store.delRoutine(r['id']); })])));
  @override Widget build(BuildContext context) => ListenableBuilder(listenable: store, builder: (_, __) {
    final k = store.key(), x = store.day(k); final cal = store.kcal(k), w = x['water'] as int, tgt = store.targetFor(k), left = tgt - cal; final routine = List<Map>.from(store.d['routine']); final done = routine.where((r) => x['st'][r['id']] == 'done').length;
    final hour = DateTime.now().hour; final greeting = hour < 12 ? 'Good morning' : hour < 17 ? 'Good afternoon' : 'Good evening';
    final who = store.name.isEmpty ? '' : ', ${store.name}';
    final ev = store.eventFor(k);
    final g = store.glasses(w), gg = store.goalGlasses;
    return Scaffold(backgroundColor: Colors.transparent, floatingActionButton: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
        FloatingActionButton.small(heroTag: 'ai', backgroundColor: violet, foregroundColor: Colors.white, tooltip: 'AI Dietician', onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DieticianScreen())), child: const Icon(Icons.auto_awesome)),
        const SizedBox(height: 10),
        FloatingActionButton.extended(heroTag: 'add', backgroundColor: pink, foregroundColor: Colors.white, onPressed: _form, icon: const Icon(Icons.add), label: const Text('Routine item')),
      ]),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 2, 16, 150), children: [
        Text('$greeting$who ♡', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700, color: ink)),
        Text(DateFormat('EEEE, d MMMM').format(DateTime.now()), style: const TextStyle(color: muted)),
        const SizedBox(height: 15),
        if (Remote.updateAvailable) Padding(padding: const EdgeInsets.only(bottom: 11), child: GlassCard(tint: const Color(0xFFE9F6FF), child: Row(children: [Icon(Icons.system_update_alt_rounded, color: violet), const SizedBox(width: 10), Expanded(child: Text('Update ${Remote.latest} is available (you have $kAppVersion)', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12))), TextButton(onPressed: () => launchDownload(), child: const Text('Get'))]))),
        if (ev != null) Padding(padding: const EdgeInsets.only(bottom: 11), child: GlassCard(tint: const Color(0xFFFFF3C9), child: Row(children: [const Text('🎉', style: TextStyle(fontSize: 24)), const SizedBox(width: 10), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${ev['title']}', style: const TextStyle(fontWeight: FontWeight.w700)), Text(ev['type'] == 'extra' ? '+${ev['extra']} kcal allowance today' : 'Streak protected today ♡', style: const TextStyle(fontSize: 11, color: muted))]))]))),
        Container(padding: const EdgeInsets.all(19), decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFFFFB9D4), Color(0xFFD9C2FF), Color(0xFFF6C7E4)], begin: Alignment.topLeft, end: Alignment.bottomRight), borderRadius: BorderRadius.circular(29), boxShadow: [BoxShadow(color: violet.withOpacity(.2), blurRadius: 23, offset: const Offset(0, 9))]), child: Column(children: [Row(children: [const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Your daily glow ✨', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17, color: heroInk)), Text('Little steps, lovely progress', style: TextStyle(fontSize: 11, color: heroInk))])), Icon(Icons.auto_awesome, color: Colors.white.withOpacity(.9), size: 28)]), const SizedBox(height: 16), Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [ring('Calories', cal / tgt, '$cal\n/ $tgt', pink, track: Colors.white.withOpacity(.7), size: 132), ring('Water', w / store.waterGoal, '$g / $gg\nglasses', violet, track: Colors.white.withOpacity(.7), size: 132)]), const SizedBox(height: 14), Wrap(spacing: 7, runSpacing: 7, alignment: WrapAlignment.center, children: [pastelPill('$left kcal left', Icons.local_fire_department), pastelPill('${store.streak}-day streak', Icons.favorite), pastelPill('${x['walk']} min walk', Icons.directions_walk)])])),
        const SizedBox(height: 13), GlassCard(tint: const Color(0xFFF2E9FF), child: Row(children: [Icon(Icons.auto_awesome, color: violet, size: 25), const SizedBox(width: 11), Expanded(child: Text(line ?? 'A little progress every day adds up. ♡', style: const TextStyle(fontWeight: FontWeight.w500))), IconButton(onPressed: _line, icon: Icon(Icons.refresh_rounded, color: violet))])),
        sectionTitle('Your daily care', subtitle: 'Quick updates for today'),
        Row(children: [Expanded(child: _metric('Water', '$g glasses', 'Goal $gg glasses · ${store.glass} ml each', Icons.water_drop_rounded, const Color(0xFF65AEEB))), const SizedBox(width: 9), Expanded(child: _metric('Walk', '${x['walk']} min', 'Movement', Icons.directions_walk_rounded, const Color(0xFF8BBF91)))]),
        const SizedBox(height: 9), GlassCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('Quick water add', style: TextStyle(fontWeight: FontWeight.w700)), Wrap(spacing: 7, children: [_chip('+1 glass', () => store.bump('water', store.glass)), _chip('+2 glasses', () => store.bump('water', store.glass * 2)), _chip('−1 glass', () => store.bump('water', -store.glass))]), const Divider(height: 18), const Text('Walk / exercise minutes', style: TextStyle(fontWeight: FontWeight.w700)), Wrap(spacing: 7, children: [_chip('+5 min', () => store.bump('walk', 5)), _chip('+15 min', () => store.bump('walk', 15)), _chip('−5 min', () => store.bump('walk', -5))])])),
        sectionTitle('Today’s routine', subtitle: '$done of ${routine.length} completed', trailing: TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RoutineScreen())), child: const Text('Manage  →'))),
        ClipRRect(borderRadius: BorderRadius.circular(30), child: LinearProgressIndicator(value: routine.isEmpty ? 0 : done / routine.length, minHeight: 7, backgroundColor: const Color(0xFFF1DCE9), color: pink)),
        const SizedBox(height: 10),
        for (var i = 0; i < routine.length; i++) GlassCard(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9), child: Row(children: [Container(width: 42, height: 42, decoration: BoxDecoration(color: _tints[i % 6], borderRadius: BorderRadius.circular(15)), child: Icon(_icons[i % 6], color: pink)), const SizedBox(width: 11), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${routine[i]['title']}', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12)), Text('${TimeOfDay(hour: routine[i]['h'], minute: routine[i]['m']).format(context)} · ${routine[i]['kcal']} kcal', style: const TextStyle(color: muted, fontSize: 11))])), IconButton(tooltip: 'Mark completed', onPressed: () => store.setSt(routine[i]['id'], 'done'), icon: Icon(x['st'][routine[i]['id']] == 'done' ? Icons.check_circle : Icons.circle_outlined, color: x['st'][routine[i]['id']] == 'done' ? const Color(0xFF79B88A) : pink)), IconButton(tooltip: 'More', onPressed: () => _menu(routine[i]), icon: const Icon(Icons.more_horiz, color: muted))])),
      ]));
  });
  Widget _metric(String title, String value, String sub, IconData icon, Color c) => GlassCard(padding: const EdgeInsets.all(13), child: Row(children: [CircleAvatar(backgroundColor: c.withOpacity(.13), child: Icon(icon, color: c)), const SizedBox(width: 8), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(fontSize: 11, color: muted)), Text(value, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)), Text(sub, style: const TextStyle(fontSize: 9, color: muted))]))]));
  Widget _chip(String t, VoidCallback f) => ActionChip(label: Text(t), onPressed: f, backgroundColor: pink.withOpacity(.12), side: BorderSide.none, shape: const StadiumBorder(), labelStyle: TextStyle(color: pink, fontWeight: FontWeight.w600));
}
