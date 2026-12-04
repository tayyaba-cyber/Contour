import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../main.dart';
import '../services/remote.dart';

const Color muted = Color(0xFF987F9B);
const Color heroInk = Color(0xFF49334F);

bool isDark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;

class GlassCard extends StatelessWidget {
  final Widget child; final EdgeInsets padding; final Color? tint;
  const GlassCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.tint});
  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final base = dark ? const Color(0xFF2B2231) : (tint ?? Colors.white);
    return ClipRRect(borderRadius: BorderRadius.circular(24), child: BackdropFilter(filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12), child: Container(padding: padding, decoration: BoxDecoration(color: base.withOpacity(dark ? .95 : .82), borderRadius: BorderRadius.circular(24), border: Border.all(color: dark ? const Color(0xFF3B2F43) : Colors.white.withOpacity(.95)), boxShadow: [BoxShadow(color: pink.withOpacity(dark ? .05 : .09), blurRadius: 20, offset: const Offset(0, 7))]), child: child)));
  }
}

Widget sectionTitle(String title, {String? subtitle, Widget? trailing}) => Padding(padding: const EdgeInsets.only(top: 19, bottom: 10), child: Row(children: [Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: ink)), if (subtitle != null) Text(subtitle, style: const TextStyle(fontSize: 11, color: muted))])), if (trailing != null) trailing]));

Widget ring(String label, double v, String txt, Color c, {Color track = const Color(0xFFFFDCEB), Color text = heroInk, double size = 124}) => Column(mainAxisSize: MainAxisSize.min, children: [
  SizedBox(width: size, height: size, child: TweenAnimationBuilder<double>(tween: Tween(begin: 0, end: v.clamp(0.0, 1.0)), duration: const Duration(milliseconds: 1100), curve: Curves.easeOutCubic, builder: (_, x, __) => Stack(alignment: Alignment.center, children: [
    SizedBox.expand(child: CircularProgressIndicator(value: x, strokeWidth: 10, strokeCap: StrokeCap.round, color: c, backgroundColor: track)),
    Container(width: size - 25, height: size - 25, decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [Colors.white.withOpacity(.98), const Color(0xFFFFF0F7).withOpacity(.7)]))),
    Text(txt, textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, height: 1.25, color: text)),
  ]))), const SizedBox(height: 7), Text(label, style: TextStyle(color: text, fontWeight: FontWeight.w600, fontSize: 12))]);

Future<List<String>?> promptFields(BuildContext c, String title, List<String> labels, [List<String>? init]) {
  final cs = [for (var i = 0; i < labels.length; i++) TextEditingController(text: init?[i] ?? '')];
  return showDialog<List<String>>(context: c, builder: (_) => AlertDialog(backgroundColor: isDark(c) ? const Color(0xFF2B2231) : const Color(0xFFFFF8FC), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)), title: Text(title, style: TextStyle(color: ink, fontWeight: FontWeight.w700)), content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [for (var i = 0; i < cs.length; i++) Padding(padding: const EdgeInsets.only(bottom: 9), child: TextField(controller: cs[i], decoration: InputDecoration(labelText: labels[i])))])), actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(c, cs.map((e) => e.text.trim()).toList()), child: const Text('Save'))]));
}

Future<bool> confirmDialog(BuildContext c, String title, String body, {String yes = 'Delete'}) async {
  final r = await showDialog<bool>(context: c, builder: (_) => AlertDialog(backgroundColor: isDark(c) ? const Color(0xFF2B2231) : const Color(0xFFFFF8FC), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)), title: Text(title, style: TextStyle(color: ink, fontWeight: FontWeight.w700)), content: Text(body), actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(yes))]));
  return r == true;
}

Widget pastelPill(String t, IconData icon, {Color? color}) {
  final col = color ?? pink;
  return Container(padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7), decoration: BoxDecoration(color: col.withOpacity(.11), borderRadius: BorderRadius.circular(30)), child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(icon, size: 15, color: col), const SizedBox(width: 5), Text(t, style: TextStyle(color: col, fontWeight: FontWeight.w600, fontSize: 12))]));
}

const Map<String, IconData> quickIcons = {
  'icecream': Icons.icecream, 'fries': Icons.fastfood, 'burger': Icons.lunch_dining, 'biscuit': Icons.bakery_dining,
  'cookie': Icons.cookie_outlined, 'pizza': Icons.local_pizza, 'coffee': Icons.coffee, 'ramen': Icons.ramen_dining,
};
IconData quickIcon(String? k) => quickIcons[k] ?? Icons.restaurant;

void launchDownload() {
  if (Remote.url.isNotEmpty) launchUrl(Uri.parse(Remote.url), mode: LaunchMode.externalApplication);
}
