import 'package:flutter/material.dart';
import '../main.dart';
import '../services/ai_service.dart';
import '../services/memory.dart';
import '../widgets/common.dart';

class DieticianScreen extends StatefulWidget {
  const DieticianScreen({super.key});
  @override
  State<DieticianScreen> createState() => _DieticianState();
}

class _DieticianState extends State<DieticianScreen> {
  AiMemory? mem;
  final ctl = TextEditingController(), scroll = ScrollController();
  bool busy = false;
  String? err;
  static const _ideas = ['What should I eat tonight?', 'Why is my weight not dropping?', 'How am I doing today?', 'Help me drink more water'];

  @override
  void initState() {
    super.initState();
    AiMemory.load(store).then((m) {
      if (mounted) setState(() => mem = m);
      _down();
    });
  }

  @override
  void dispose() {
    final m = mem;
    if (m != null && m.unsummarized > 0) m.refreshSummary(store); // background memory update
    ctl.dispose();
    scroll.dispose();
    super.dispose();
  }

  void _down() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (scroll.hasClients) scroll.animateTo(scroll.position.maxScrollExtent + 120, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      });

  Future<void> send([String? preset]) async {
    final m = mem;
    final t = (preset ?? ctl.text).trim();
    if (m == null || t.isEmpty || busy) return;
    ctl.clear();
    var history = m.chat.length > 12 ? m.chat.sublist(m.chat.length - 12) : List<ChatMsg>.from(m.chat);
    while (history.isNotEmpty && history.first.role != 'user') {
      history = history.sublist(1);
    }
    setState(() {
      m.chat.add(ChatMsg('user', t));
      busy = true;
      err = null;
    });
    _down();
    try {
      final r = await Ai.service(store).dieticianReply(message: t, history: history, context: Ai.snapshot(store), memory: m.summary);
      m.chat.add(ChatMsg('model', r.trim()));
      m.unsummarized++;
      await m.save(store);
      if (m.unsummarized >= 3) m.refreshSummary(store);
    } catch (e) {
      m.chat.removeLast();
      ctl.text = t;
      err = friendlyAiError(e);
    } finally {
      if (mounted) setState(() => busy = false);
      _down();
    }
  }

  Widget _bubble(ChatMsg c) {
    final me = c.role == 'user';
    return Align(
      alignment: me ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .8),
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: me ? pink : (isDark(context) ? const Color(0xFF2B2231) : Colors.white),
          borderRadius: BorderRadius.only(topLeft: const Radius.circular(20), topRight: const Radius.circular(20), bottomLeft: Radius.circular(me ? 20 : 5), bottomRight: Radius.circular(me ? 5 : 20)),
          boxShadow: [BoxShadow(color: pink.withOpacity(.08), blurRadius: 10, offset: const Offset(0, 3))],
        ),
        child: SelectableText(c.text, style: TextStyle(color: me ? Colors.white : null, fontSize: 13, height: 1.4)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final chat = mem?.chat ?? <ChatMsg>[];
    return Scaffold(
      appBar: AppBar(title: Row(children: [Icon(Icons.auto_awesome, color: violet), const SizedBox(width: 8), const Text('AI Dietician', style: TextStyle(fontWeight: FontWeight.w700))])),
      body: Column(children: [
        Expanded(
          child: mem == null
              ? Center(child: CircularProgressIndicator(color: pink))
              : ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(14, 8, 14, 8), children: [
                  if (chat.isEmpty) ...[
                    const SizedBox(height: 10),
                    GlassCard(tint: const Color(0xFFF2E9FF), child: Text('Hi${store.name.isEmpty ? '' : ' ${store.name}'} ♡ I\'m your personal dietician. I can see your calories, water, routine and progress, and I\'ll remember your goals and struggles. Ask me anything!', style: const TextStyle(fontSize: 13, height: 1.4))),
                    const SizedBox(height: 10),
                    Wrap(spacing: 8, runSpacing: 8, children: [for (final i in _ideas) ActionChip(label: Text(i, style: TextStyle(color: pink, fontSize: 12)), backgroundColor: pink.withOpacity(.1), side: BorderSide.none, onPressed: () => send(i))]),
                  ],
                  for (final c in chat) _bubble(c),
                  if (busy) Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.all(10), child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: violet)))),
                  if (err != null) Padding(padding: const EdgeInsets.all(8), child: Text(err!, style: const TextStyle(color: Colors.redAccent, fontSize: 12))),
                ]),
        ),
        const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Text('General wellness guidance, not medical advice.', style: TextStyle(fontSize: 9, color: muted))),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
            child: Row(children: [
              Expanded(child: TextField(controller: ctl, minLines: 1, maxLines: 4, textCapitalization: TextCapitalization.sentences, onSubmitted: (_) => send(), decoration: const InputDecoration(hintText: 'Ask your dietician…'))),
              const SizedBox(width: 8),
              IconButton.filled(style: IconButton.styleFrom(backgroundColor: pink), onPressed: busy ? null : () => send(), icon: const Icon(Icons.send_rounded, color: Colors.white)),
            ]),
          ),
        ),
      ]),
    );
  }
}
