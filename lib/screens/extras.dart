import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../main.dart';
import '../services/ai_service.dart';
import '../widgets/common.dart';

class ExtrasScreen extends StatefulWidget { const ExtrasScreen({super.key}); @override State<ExtrasScreen> createState() => _E(); }
class _E extends State<ExtrasScreen> {
  final n = TextEditingController(), k = TextEditingController(); bool busy = false; String? err;
  @override void dispose() { n.dispose(); k.dispose(); super.dispose(); }
  Future<void> pick(ImageSource source) async { try { final f = await ImagePicker().pickImage(source: source, maxWidth: 1024, imageQuality: 80); if (f == null) return; setState(() { busy = true; err = null; }); final r = await Ai.analyzeFood(store, await f.readAsBytes(), n.text); n.text = '${r['name']}'; k.text = '${(r['kcal'] as num).round()}'; } catch (e) { err = friendlyAiError(e); } finally { if (mounted) setState(() => busy = false); } }
  void add() { final c = int.tryParse(k.text); if (c == null || c < 0 || n.text.trim().isEmpty) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter a food name and valid calories.'))); return; } store.addExtra(n.text.trim(), c); n.clear(); k.clear(); }

  Future<void> _editQuick([Map? q]) async {
    final nm = TextEditingController(text: q == null ? '' : '${q['name']}'), kc = TextEditingController(text: q == null ? '' : '${q['kcal']}');
    String icon = q == null ? 'icecream' : '${q['icon']}';
    final ok = await showDialog<bool>(context: context, builder: (c) => StatefulBuilder(builder: (c, setD) => AlertDialog(
      backgroundColor: isDark(c) ? const Color(0xFF2B2231) : const Color(0xFFFFF8FC), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
      title: Text(q == null ? 'New quick-add' : 'Edit quick-add', style: TextStyle(color: ink, fontWeight: FontWeight.w700)),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: nm, decoration: const InputDecoration(labelText: 'Item name')), const SizedBox(height: 9),
        TextField(controller: kc, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Calories')), const SizedBox(height: 11),
        Wrap(spacing: 6, runSpacing: 6, children: [for (final e in quickIcons.entries) ChoiceChip(label: Icon(e.value, size: 20, color: icon == e.key ? Colors.white : pink), selected: icon == e.key, selectedColor: pink, showCheckmark: false, onSelected: (_) => setD(() => icon = e.key))]),
      ])),
      actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Save'))])));
    if (ok != true) return;
    final cal = int.tryParse(kc.text.trim());
    if (nm.text.trim().isEmpty || cal == null || cal < 0) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter a name and valid calories.'))); return; }
    store.upsertQuick(q?['id'], nm.text.trim(), cal, icon);
  }

  void _quickMenu(Map q) => showModalBottomSheet(context: context, backgroundColor: isDark(context) ? const Color(0xFF2B2231) : const Color(0xFFFFF8FC), shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(25))), builder: (_) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [ListTile(leading: Icon(Icons.edit, color: pink), title: const Text('Edit'), onTap: () { Navigator.pop(context); _editQuick(q); }), ListTile(leading: Icon(Icons.delete_outline, color: pink), title: const Text('Delete'), onTap: () async { Navigator.pop(context); if (await confirmDialog(context, 'Delete quick-add?', '"${q['name']}" will be removed from your list.')) store.delQuick(q['id']); })])));

  @override Widget build(BuildContext context) => ListenableBuilder(listenable: store, builder: (_, __) {
    final quick = List<Map>.from(store.d['quick']);
    final extras = store.day(store.key())['extras'] as List;
    return ListView(padding: const EdgeInsets.fromLTRB(15, 5, 15, 25), children: [
    Text('A little something? ♡', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)), const Text('Log your extras with love, not guilt.', style: TextStyle(color: muted)),
    sectionTitle('Quick add', subtitle: 'Your own snack favourites', trailing: TextButton.icon(onPressed: _editQuick, icon: const Icon(Icons.add, size: 18), label: const Text('Add'))),
    if (quick.isEmpty) const GlassCard(child: Center(child: Padding(padding: EdgeInsets.all(12), child: Text('No quick-adds yet. Tap “Add” to create your first one ♡', textAlign: TextAlign.center, style: TextStyle(color: muted)))))
    else GridView.count(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), crossAxisCount: 2, mainAxisSpacing: 9, crossAxisSpacing: 9, childAspectRatio: 1.65, children: [for (final q in quick) InkWell(onTap: () => store.addExtra('${q['name']}', (q['kcal'] as num).toInt()), borderRadius: BorderRadius.circular(21), child: GlassCard(padding: const EdgeInsets.all(12), tint: const Color(0xFFFFF9FC), child: Stack(children: [Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [Icon(quickIcon('${q['icon']}'), color: pink, size: 24), const SizedBox(height: 5), Text('${q['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 11)), Text('${q['kcal']} kcal  ·  + Add', style: const TextStyle(color: muted, fontSize: 10))]), Positioned(right: -8, top: -10, child: IconButton(visualDensity: VisualDensity.compact, onPressed: () => _quickMenu(q), icon: const Icon(Icons.more_horiz, size: 18, color: muted)))])))]),
    sectionTitle('Scan food with AI ✨', subtitle: 'Estimate calories from a food photo'), GlassCard(tint: const Color(0xFFF1E9FF), child: Column(children: [Row(children: [Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: violet.withOpacity(.14), borderRadius: BorderRadius.circular(17)), child: Icon(Icons.auto_awesome, color: violet, size: 28)), const SizedBox(width: 12), const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Your smart food assistant', style: TextStyle(fontWeight: FontWeight.w700)), Text('Take a photo or choose from gallery', style: TextStyle(fontSize: 11, color: muted))]))]), const SizedBox(height: 12), Row(children: [Expanded(child: OutlinedButton.icon(onPressed: busy ? null : () => pick(ImageSource.camera), icon: const Icon(Icons.camera_alt_outlined), label: const Text('Camera'))), const SizedBox(width: 8), Expanded(child: FilledButton.icon(style: FilledButton.styleFrom(backgroundColor: violet), onPressed: busy ? null : () => pick(ImageSource.gallery), icon: const Icon(Icons.photo_library_outlined), label: const Text('Gallery')))]), if (busy) Padding(padding: const EdgeInsets.only(top: 13), child: Column(children: [CircularProgressIndicator(color: violet), const SizedBox(height: 7), const Text('Analysing your food…', style: TextStyle(fontSize: 12))])), if (err != null) Padding(padding: const EdgeInsets.only(top: 9), child: Text(err!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)))])),
    sectionTitle('Manual entry', subtitle: 'Review or edit the AI estimate before saving'), GlassCard(child: Column(children: [TextField(controller: n, decoration: const InputDecoration(labelText: 'Food name / description', prefixIcon: Icon(Icons.restaurant))), const SizedBox(height: 9), TextField(controller: k, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Calories', prefixIcon: Icon(Icons.local_fire_department))), const SizedBox(height: 10), SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: add, icon: const Icon(Icons.add), label: const Text('Add to today')))])),
    sectionTitle("Today's extras", subtitle: 'Your logged snacks and treats'), if (extras.isEmpty) const GlassCard(child: Center(child: Padding(padding: EdgeInsets.all(15), child: Text('Nothing logged yet. Your first entry will appear here ♡', textAlign: TextAlign.center, style: TextStyle(color: muted))))) else for (final e in extras.asMap().entries) Padding(padding: const EdgeInsets.only(bottom: 8), child: GlassCard(child: Row(children: [CircleAvatar(backgroundColor: pink.withOpacity(.12), child: Icon(Icons.cookie_outlined, color: pink)), const SizedBox(width: 10), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(e.value['name'], style: const TextStyle(fontWeight: FontWeight.w600)), Text('${e.value['kcal']} kcal', style: const TextStyle(color: muted, fontSize: 11))])), IconButton(onPressed: () => store.delExtra(e.key), icon: Icon(Icons.delete_outline, color: pink))]))),
  ]);
  });
}
