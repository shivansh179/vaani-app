import 'package:flutter/material.dart';

import '../app/format.dart';
import '../app/theme.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../widgets/conversation_card.dart';

class MemoryScreen extends StatefulWidget {
  final FocusNode searchFocus;
  const MemoryScreen({super.key, required this.searchFocus});

  @override
  State<MemoryScreen> createState() => _MemoryScreenState();
}

class _MemoryScreenState extends State<MemoryScreen> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  bool _matches(AppState state, Conversation c, String q) {
    if (q.isEmpty) return true;
    final hay = [
      c.title,
      ...c.keyPoints,
      ...c.decisions,
      ...c.transcript.map((l) => l.text),
      ...c.peopleIds.map((id) => state.person(id).name),
    ].join(' ').toLowerCase();
    return hay.contains(q);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final q = _query.text.trim().toLowerCase();
    final items = state.conversations.where((c) => _matches(state, c, q)).toList();

    final groups = <String, List<Conversation>>{};
    for (final c in items) {
      groups.putIfAbsent(formatDay(c.startedAt), () => []).add(c);
    }

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(VSpace.lg, VSpace.lg, VSpace.lg, VSpace.xxl),
        children: [
          const Text('Memory', style: VText.title),
          const SizedBox(height: VSpace.md),
          TextField(
            controller: _query,
            focusNode: widget.searchFocus,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: 'Search people, amounts, words…',
              suffixIcon: _query.text.isEmpty
                  ? null
                  : IconButton(icon: const Icon(Icons.close), onPressed: () => setState(_query.clear)),
            ),
          ),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: VSpace.xxl),
              child: Column(
                children: [
                  const Icon(Icons.search_off, size: 48, color: VColors.n5),
                  const SizedBox(height: VSpace.md),
                  Text(
                    q.isEmpty ? 'No conversations yet' : 'Nothing found for "${_query.text}"',
                    style: VText.body.copyWith(color: VColors.n7),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          for (final entry in groups.entries) ...[
            Padding(
              padding: const EdgeInsets.only(top: VSpace.xl, bottom: VSpace.sm),
              child: Text(entry.key, style: VText.label.copyWith(color: VColors.n7)),
            ),
            for (final c in entry.value)
              Padding(
                padding: const EdgeInsets.only(bottom: VSpace.sm),
                child: ConversationCard(c),
              ),
          ],
        ],
      ),
    );
  }
}
