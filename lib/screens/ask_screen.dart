import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../data/app_state.dart';
import '../data/plan.dart';
import '../services/api.dart';
import '../widgets/common.dart';
import 'conversation_screen.dart';

/// Ask questions about past conversations (Pro). Answers come from the server (Claude).
class AskScreen extends StatefulWidget {
  const AskScreen({super.key});

  @override
  State<AskScreen> createState() => _AskScreenState();
}

class _Turn {
  final String question;
  String? answer;
  String? error;
  List<(String, String)> sources = const [];
  _Turn(this.question);
}

class _AskScreenState extends State<AskScreen> {
  final _ctrl = TextEditingController();
  final _scroll = ScrollController();
  final List<_Turn> _turns = [];
  bool _busy = false;

  static const _examples = [
    'What did we agree on price?',
    'What do I need to do this week?',
    'What did the doctor say about medicines?',
  ];

  Future<void> _ask(String q) async {
    q = q.trim();
    if (q.length < 2 || _busy) return;
    final state = AppScope.read(context);
    final turn = _Turn(q);
    setState(() {
      _turns.add(turn);
      _busy = true;
      _ctrl.clear();
    });
    _scrollDown();
    try {
      final r = await state.ask(q);
      turn
        ..answer = r.answer
        ..sources = r.sources;
    } on ApiException catch (e) {
      turn.error = e.message;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    _scrollDown();
  }

  void _scrollDown() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_scroll.hasClients) {
      _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    }
  });

  @override
  void dispose() {
    _ctrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final unlocked = state.plan.has(PlanFeature.askMemory);
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(VSpace.lg, VSpace.lg, VSpace.lg, VSpace.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Ask', style: VText.title),
                const SizedBox(height: VSpace.xs),
                Text('Ask anything about your past conversations', style: VText.body.copyWith(color: VColors.n7)),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              controller: _scroll,
              padding: const EdgeInsets.all(VSpace.lg),
              children: [
                if (_turns.isEmpty)
                  for (final q in _examples)
                    Padding(
                      padding: const EdgeInsets.only(bottom: VSpace.sm),
                      child: VCard(
                        onTap: () => unlocked ? _ask(q) : showUpgradeSheet(context, PlanFeature.askMemory),
                        child: Row(
                          children: [
                            const Icon(Icons.auto_awesome, color: VColors.primary, size: 20),
                            const SizedBox(width: VSpace.md),
                            Expanded(child: Text(q, style: VText.body)),
                            if (!unlocked) const Icon(Icons.lock_outline, size: 18, color: VColors.n6),
                          ],
                        ),
                      ),
                    ),
                for (final t in _turns) ...[
                  Align(
                    alignment: Alignment.centerRight,
                    child: Container(
                      margin: const EdgeInsets.only(left: 48, bottom: VSpace.sm),
                      padding: const EdgeInsets.symmetric(horizontal: VSpace.md, vertical: VSpace.sm + 2),
                      decoration: BoxDecoration(color: VColors.primary, borderRadius: BorderRadius.circular(VRadius.card)),
                      child: Text(t.question, style: VText.body.copyWith(color: VColors.onPrimary)),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: 32, bottom: VSpace.lg),
                    child: VCard(
                      child: t.answer == null && t.error == null
                          ? const Row(
                              children: [
                                SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                                SizedBox(width: VSpace.md),
                                Text('Looking through your conversations…', style: VText.body),
                              ],
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (t.error != null)
                                  Text(t.error!, style: VText.body.copyWith(color: VColors.error))
                                else ...[
                                  const AiBadge(),
                                  const SizedBox(height: VSpace.sm),
                                  Text(t.answer!, style: VText.body),
                                ],
                                if (t.sources.isNotEmpty) ...[
                                  const SizedBox(height: VSpace.md),
                                  Wrap(
                                    spacing: VSpace.sm,
                                    runSpacing: VSpace.xs,
                                    children: [
                                      for (final (id, title) in t.sources)
                                        ActionChip(
                                          avatar: const Icon(Icons.chat_bubble_outline, size: 16),
                                          label: Text(title, overflow: TextOverflow.ellipsis),
                                          onPressed: () => Navigator.of(
                                            context,
                                          ).push(MaterialPageRoute(builder: (_) => ConversationScreen(conversationId: id))),
                                        ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (!unlocked)
            Padding(
              padding: const EdgeInsets.all(VSpace.lg),
              child: FilledButton.icon(
                onPressed: () => showUpgradeSheet(context, PlanFeature.askMemory),
                icon: const Icon(Icons.lock_open),
                label: const Text('Unlock Ask with Pro'),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(VSpace.lg, VSpace.sm, VSpace.lg, VSpace.lg),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _ctrl,
                      textInputAction: TextInputAction.send,
                      onSubmitted: _ask,
                      decoration: const InputDecoration(hintText: 'Ask about your conversations'),
                    ),
                  ),
                  const SizedBox(width: VSpace.sm),
                  IconButton.filled(
                    tooltip: 'Ask',
                    onPressed: _busy ? null : () => _ask(_ctrl.text),
                    icon: const Icon(Icons.arrow_upward),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
