import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../app/copy.dart';
import '../app/format.dart';
import '../app/theme.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../data/plan.dart';
import '../widgets/common.dart';
import 'processing_screen.dart';

class ConversationScreen extends StatefulWidget {
  final String conversationId;
  final bool justFinished;
  const ConversationScreen({super.key, required this.conversationId, this.justFinished = false});

  @override
  State<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends State<ConversationScreen> with SingleTickerProviderStateMixin {
  late final _tabs = TabController(length: 3, vsync: this);
  Duration? _highlight;

  void _jumpToTranscript(Duration at) {
    setState(() => _highlight = at);
    _tabs.animateTo(1);
  }

  String _asText(AppState state, Conversation c) {
    final b = StringBuffer('${c.title}\n${formatDay(c.startedAt)} · ${formatTime(c.startedAt)} · ${formatMinutes(c.length)}\n\n');
    b.writeln('Key points');
    for (final p in c.keyPoints) {
      b.writeln('• $p');
    }
    if (c.decisions.isNotEmpty) {
      b.writeln('\nDecisions');
      for (final d in c.decisions) {
        b.writeln('✓ $d');
      }
    }
    final tasks = state.tasksFor(c.id).where((t) => !t.done).toList();
    if (tasks.isNotEmpty) {
      b.writeln('\nTasks');
      for (final t in tasks) {
        b.writeln('☐ ${t.title}${t.due != null ? ' — ${formatDue(t.due!)}' : ''}');
      }
    }
    b.write('\n— via ${Copy.appName}');
    return b.toString();
  }

  Future<void> _copySummary(AppState state, Conversation c) async {
    await Clipboard.setData(ClipboardData(text: _asText(state, c)));
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Summary copied')));
  }

  Future<void> _share(AppState state, Conversation c) =>
      SharePlus.instance.share(ShareParams(text: _asText(state, c), subject: c.title));

  /// Opens WhatsApp with the summary filled in (falls back to the share sheet).
  Future<void> _whatsApp(AppState state, Conversation c) async {
    final uri = Uri.parse('whatsapp://send?text=${Uri.encodeComponent(_asText(state, c))}');
    try {
      const channel = MethodChannel('vaani/recording');
      final ok = await channel.invokeMethod<bool>('openUrl', {'url': uri.toString()}) ?? false;
      if (ok) return;
    } catch (_) {}
    await _share(state, c);
  }

  Future<void> _rename(AppState state, Conversation c) async {
    final name = await askText(context, title: 'Rename conversation', initial: c.title);
    if (name != null && name.isNotEmpty) state.renameConversation(c, name);
  }

  Future<void> _delete(AppState state, Conversation c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this conversation?'),
        content: const Text('The summary, transcript and its tasks will be removed. You can undo right after.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: VColors.error),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    final undo = state.deleteConversation(c);
    messenger.showSnackBar(
      SnackBar(
        content: const Text('Conversation deleted'),
        persist: false,
        action: SnackBarAction(label: 'Undo', onPressed: undo),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    if (widget.justFinished) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final c = AppScope.of(context).conversation(widget.conversationId);
        final message = c == null || c.isReady ? 'Summary ready' : 'Transcript ready · the summary needs a retry';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      });
    }
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final c = state.conversation(widget.conversationId);
    if (c == null) return const Scaffold(body: Center(child: Text('This conversation was deleted')));
    final openCount = state.tasksFor(c.id).where((t) => !t.done).length;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Text(c.title, style: VText.headline, maxLines: 2, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(tooltip: 'Copy summary', icon: const Icon(Icons.share_outlined), onPressed: () => _copySummary(state, c)),
          PopupMenuButton<String>(
            onSelected: (v) => v == 'rename' ? _rename(state, c) : _delete(state, c),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'rename', child: Text('Rename')),
              PopupMenuItem(
                value: 'delete',
                child: Text('Delete', style: TextStyle(color: VColors.error)),
              ),
            ],
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(96),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: VSpace.lg),
                child: Row(
                  children: [
                    TagChip(c.mode.label, strong: c.mode != Mode.general),
                    const SizedBox(width: VSpace.md),
                    Expanded(
                      child: Text(
                        '${formatDay(c.startedAt)} · ${formatTime(c.startedAt)} · ${formatMinutes(c.length)} · ${c.language}',
                        style: VText.label.copyWith(color: VColors.n7, fontWeight: FontWeight.w400),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: VSpace.sm),
              TabBar(
                controller: _tabs,
                tabs: [
                  const Tab(text: 'Summary'),
                  const Tab(text: 'Transcript'),
                  Tab(text: openCount > 0 ? 'Tasks ($openCount)' : 'Tasks'),
                ],
              ),
            ],
          ),
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _SummaryTab(
            conversation: c,
            onCopy: () => _copySummary(state, c),
            onShare: () => _share(state, c),
            onWhatsApp: () => _whatsApp(state, c),
            onSeeTasks: () => _tabs.animateTo(2),
          ),
          _TranscriptTab(conversation: c, highlight: _highlight),
          _TasksTab(conversation: c, onSource: _jumpToTranscript),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------

class _SummaryTab extends StatelessWidget {
  final Conversation conversation;
  final VoidCallback onCopy;
  final VoidCallback onShare;
  final VoidCallback onWhatsApp;
  final VoidCallback onSeeTasks;
  const _SummaryTab({
    required this.conversation,
    required this.onCopy,
    required this.onShare,
    required this.onWhatsApp,
    required this.onSeeTasks,
  });

  Future<void> _edit(BuildContext context, AppState state) async {
    final c = conversation;
    final text = await askText(context, title: 'Edit key points', initial: c.keyPoints.join('\n'), multiline: true);
    if (text == null) return;
    state.setKeyPoints(c, text.split('\n').map((s) => s.trim()).where((s) => s.isNotEmpty).toList());
  }

  Future<void> _regenerate(BuildContext context, AppState state) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Regenerate summary?'),
        content: const Text('The AI will write the summary again from the transcript.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Regenerate')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final nav = Navigator.of(context);
    await state.regenerate(conversation);
    // While the AI rewrites it, show progress; the summary opens again when it's ready.
    nav.pushReplacement(MaterialPageRoute(builder: (_) => ProcessingScreen(conversationId: conversation.id)));
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final c = conversation;
    final tasks = state.tasksFor(c.id).where((t) => !t.done).toList();
    final people = c.peopleIds.map(state.person).toList()..sort((a, b) => a.isMe ? 1 : (b.isMe ? -1 : 0));
    final canWhatsApp = state.plan.has(PlanFeature.whatsappSummaries);

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(VSpace.lg),
            children: [
              if (c.stage == ProcessingStage.failed) ...[
                VCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.error_outline, color: VColors.error),
                          SizedBox(width: VSpace.sm),
                          Expanded(child: Text('No summary yet', style: VText.headline)),
                        ],
                      ),
                      const SizedBox(height: VSpace.sm),
                      Text(c.error ?? 'The summary couldn\'t be made.', style: VText.body.copyWith(color: VColors.n7)),
                      const SizedBox(height: VSpace.md),
                      FilledButton.icon(
                        onPressed: () => state.retry(c),
                        icon: const Icon(Icons.refresh),
                        label: const Text('Try again'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: VSpace.md),
              ],
              if (c.keyPoints.isNotEmpty) ...[
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  runSpacing: VSpace.xs,
                  children: [
                    const AiBadge(),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton.icon(
                          onPressed: () => _edit(context, state),
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          label: const Text('Edit'),
                        ),
                        TextButton.icon(
                          onPressed: () => _regenerate(context, state),
                          icon: const Icon(Icons.refresh, size: 18),
                          label: const Text('Regenerate'),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: VSpace.md),
                VCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Key points', style: VText.headline),
                      const SizedBox(height: VSpace.sm),
                      for (final p in c.keyPoints) Bullet(p),
                    ],
                  ),
                ),
              ],
              if (c.decisions.isNotEmpty) ...[
                const SizedBox(height: VSpace.md),
                VCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Decisions', style: VText.headline),
                      const SizedBox(height: VSpace.sm),
                      for (final d in c.decisions)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Padding(
                                padding: EdgeInsets.only(top: 2),
                                child: Icon(Icons.check_circle_outline, color: VColors.success, size: 22),
                              ),
                              const SizedBox(width: VSpace.md),
                              Expanded(child: Text(d, style: VText.body)),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: VSpace.md),
              VCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Expanded(child: Text('Tasks', style: VText.headline)),
                        if (tasks.length > 2) TextButton(onPressed: onSeeTasks, child: Text('All ${tasks.length}')),
                      ],
                    ),
                    const SizedBox(height: VSpace.xs),
                    if (tasks.isEmpty) Text('No open tasks', style: VText.body.copyWith(color: VColors.n7)),
                    for (final t in tasks.take(2))
                      Padding(
                        padding: const EdgeInsets.only(bottom: VSpace.sm),
                        child: TaskRow(task: t, onToggle: () => state.toggleTask(t)),
                      ),
                    TextButton.icon(
                      onPressed: () => addTaskDialog(context, state, c.id),
                      icon: const Icon(Icons.add),
                      label: const Text('Add task'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: VSpace.md),
              VCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('People', style: VText.headline),
                    const SizedBox(height: VSpace.sm),
                    for (final p in people)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            PersonAvatar(p, size: 40),
                            const SizedBox(width: VSpace.md),
                            Expanded(
                              child: Text(p.isMe ? 'You' : (p.org == null ? p.name : '${p.name} · ${p.org}'), style: VText.body),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: VSpace.md),
              Row(
                children: [
                  Expanded(
                    child: _TonalButton(icon: Icons.ios_share, label: 'Share', onTap: onShare),
                  ),
                  const SizedBox(width: VSpace.md),
                  Expanded(
                    child: _TonalButton(icon: Icons.copy, label: 'Copy text', onTap: onCopy),
                  ),
                ],
              ),
            ],
          ),
        ),
        _BottomBar(
          child: FilledButton.icon(
            onPressed: () => canWhatsApp ? onWhatsApp() : showUpgradeSheet(context, PlanFeature.whatsappSummaries),
            icon: Icon(canWhatsApp ? Icons.chat_outlined : Icons.lock_outline),
            label: const Text('Send to WhatsApp'),
          ),
        ),
      ],
    );
  }
}

class _TonalButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _TonalButton({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return FilledButton.tonalIcon(
      onPressed: onTap,
      icon: Icon(icon),
      label: Text(label),
      style: FilledButton.styleFrom(
        backgroundColor: VColors.primaryContainer,
        foregroundColor: VColors.primary,
        minimumSize: const Size.fromHeight(52),
        shape: const StadiumBorder(),
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  final Widget child;
  const _BottomBar({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: VColors.n1,
        border: Border(top: BorderSide(color: VColors.n3)),
      ),
      padding: const EdgeInsets.fromLTRB(VSpace.lg, VSpace.md, VSpace.lg, VSpace.md),
      child: SafeArea(top: false, child: child),
    );
  }
}

// ---------------------------------------------------------------------------

class _TranscriptTab extends StatefulWidget {
  final Conversation conversation;
  final Duration? highlight;
  const _TranscriptTab({required this.conversation, this.highlight});

  @override
  State<_TranscriptTab> createState() => _TranscriptTabState();
}

class _TranscriptTabState extends State<_TranscriptTab> {
  final _query = TextEditingController();
  final _keys = <Duration, GlobalKey>{};

  @override
  void didUpdateWidget(covariant _TranscriptTab old) {
    super.didUpdateWidget(old);
    if (widget.highlight != null && widget.highlight != old.highlight) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _keys[widget.highlight]?.currentContext;
        if (ctx != null) Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 300), alignment: 0.2);
      });
    }
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _editLine(AppState state, TranscriptLine line) async {
    final text = await askText(context, title: 'Edit line', initial: line.text, multiline: true);
    if (text == null || text.isEmpty) return;
    state.editLine(widget.conversation, line, text);
  }

  Future<void> _renameSpeakers(AppState state) async {
    final ids = widget.conversation.transcript.map((l) => l.speakerId).toSet().where((id) => !state.person(id).isMe).toList();
    await showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(VSpace.xl, 0, VSpace.xl, VSpace.sm),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('Speakers', style: VText.title),
              ),
            ),
            for (final id in ids)
              ListTile(
                leading: PersonAvatar(state.person(id), size: 36),
                title: Text(state.person(id).name),
                trailing: const Icon(Icons.edit_outlined),
                onTap: () async {
                  final n = await askText(ctx, title: 'Rename speaker', initial: state.person(id).name);
                  if (n != null) state.renamePerson(id, n);
                },
              ),
            const SizedBox(height: VSpace.md),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final q = _query.text.trim().toLowerCase();
    final lines = widget.conversation.transcript.where((l) => q.isEmpty || l.text.toLowerCase().contains(q)).toList();

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(VSpace.lg),
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _query,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search in transcript'),
                    ),
                  ),
                  const SizedBox(width: VSpace.sm),
                  _TonalSmall(icon: Icons.people_outline, label: 'Speakers', onTap: () => _renameSpeakers(state)),
                ],
              ),
              const SizedBox(height: VSpace.md),
              Text('✦ Automatic transcript · Tap any line to edit', style: VText.caption.copyWith(fontSize: 13)),
              const SizedBox(height: VSpace.md),
              if (lines.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(VSpace.xl),
                  child: Text(
                    'No lines match "${_query.text}"',
                    textAlign: TextAlign.center,
                    style: VText.body.copyWith(color: VColors.n7),
                  ),
                ),
              for (final l in lines)
                Padding(
                  key: _keys.putIfAbsent(l.at, () => GlobalKey()),
                  padding: const EdgeInsets.only(bottom: VSpace.md),
                  child: _LineCard(
                    line: l,
                    speaker: state.person(l.speakerId),
                    query: q,
                    highlighted: widget.highlight == l.at,
                    onTap: () => _editLine(state, l),
                  ),
                ),
            ],
          ),
        ),
        _BottomBar(
          child: FilledButton(
            onPressed: () async {
              final text = widget.conversation.transcript
                  .map(
                    (l) =>
                        '[${formatTimecode(l.at)}] ${state.person(l.speakerId).isMe ? 'You' : state.person(l.speakerId).firstName}: ${l.text}',
                  )
                  .join('\n');
              await Clipboard.setData(ClipboardData(text: text));
              if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Transcript copied')));
            },
            child: const Text('Copy transcript'),
          ),
        ),
      ],
    );
  }
}

class _TonalSmall extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _TonalSmall({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return FilledButton.tonalIcon(
      onPressed: onTap,
      icon: Icon(icon),
      label: Text(label),
      style: FilledButton.styleFrom(
        backgroundColor: VColors.primaryContainer,
        foregroundColor: VColors.primary,
        minimumSize: const Size(0, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(VRadius.chip)),
      ),
    );
  }
}

class _LineCard extends StatelessWidget {
  final TranscriptLine line;
  final Person speaker;
  final String query;
  final bool highlighted;
  final VoidCallback onTap;
  const _LineCard({
    required this.line,
    required this.speaker,
    required this.query,
    required this.highlighted,
    required this.onTap,
  });

  List<TextSpan> _spans() {
    final text = line.text;
    final marks = <(int, int, bool)>[]; // start, end, isLowConfidence
    if (line.lowConfidenceWord != null) {
      final i = text.indexOf(line.lowConfidenceWord!);
      if (i >= 0) marks.add((i, i + line.lowConfidenceWord!.length, true));
    }
    if (query.isNotEmpty) {
      final lower = text.toLowerCase();
      var i = lower.indexOf(query);
      while (i >= 0) {
        marks.add((i, i + query.length, false));
        i = lower.indexOf(query, i + query.length);
      }
    }
    marks.sort((a, b) => a.$1.compareTo(b.$1));
    final spans = <TextSpan>[];
    var pos = 0;
    for (final m in marks) {
      if (m.$1 < pos) continue;
      spans.add(TextSpan(text: text.substring(pos, m.$1)));
      spans.add(
        TextSpan(
          text: text.substring(m.$1, m.$2),
          style: m.$3
              ? const TextStyle(
                  decoration: TextDecoration.underline,
                  decorationStyle: TextDecorationStyle.dotted,
                  decorationColor: VColors.accentText,
                  decorationThickness: 2,
                )
              : const TextStyle(backgroundColor: VColors.accentContainer),
        ),
      );
      pos = m.$2;
    }
    spans.add(TextSpan(text: text.substring(pos)));
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(VRadius.card),
        side: BorderSide(color: highlighted ? VColors.primary : VColors.n3, width: highlighted ? 2 : 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(VSpace.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(color: speaker.color, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: VSpace.sm),
                  Expanded(
                    child: Text(
                      speaker.isMe ? 'You' : speaker.firstName,
                      style: VText.label.copyWith(color: speaker.color, fontWeight: FontWeight.w600, fontSize: 15),
                    ),
                  ),
                  Text(
                    formatTimecode(line.at),
                    style: VText.caption.copyWith(fontSize: 13, fontFeatures: const [FontFeature.tabularFigures()]),
                  ),
                ],
              ),
              const SizedBox(height: VSpace.sm),
              Text.rich(TextSpan(style: VText.body.copyWith(height: 1.6), children: _spans())),
              if (line.lowConfidenceWord != null) ...[
                const SizedBox(height: VSpace.sm),
                Row(
                  children: [
                    const Icon(Icons.help_outline, size: 16, color: VColors.accentText),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        '"${line.lowConfidenceWord}" may be wrong · tap to fix',
                        style: VText.caption.copyWith(color: VColors.accentText, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------

class _TasksTab extends StatelessWidget {
  final Conversation conversation;
  final ValueChanged<Duration> onSource;
  const _TasksTab({required this.conversation, required this.onSource});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final tasks = state.tasksFor(conversation.id);
    final hasLine = conversation.transcript.map((l) => l.at).toSet();
    return ListView(
      padding: const EdgeInsets.all(VSpace.lg),
      children: [
        Text('✦ AI-found tasks · Edit anything', style: VText.caption.copyWith(fontSize: 13)),
        const SizedBox(height: VSpace.md),
        VCard(
          padding: const EdgeInsets.fromLTRB(VSpace.sm, VSpace.sm, VSpace.lg, VSpace.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (tasks.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(VSpace.md),
                  child: Text('No tasks found in this conversation', style: VText.body.copyWith(color: VColors.n7)),
                ),
              for (var i = 0; i < tasks.length; i++) ...[
                if (i > 0) const Padding(padding: EdgeInsets.only(left: 48), child: Divider()),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: VSpace.sm),
                  child: TaskRow(
                    task: tasks[i],
                    showSource: tasks[i].sourceAt != null && hasLine.contains(tasks[i].sourceAt),
                    onSourceTap: () => onSource(tasks[i].sourceAt!),
                    onToggle: () => state.toggleTask(tasks[i]),
                  ),
                ),
              ],
              Padding(
                padding: const EdgeInsets.only(left: VSpace.sm),
                child: TextButton.icon(
                  onPressed: () => addTaskDialog(context, state, conversation.id),
                  icon: const Icon(Icons.add),
                  label: const Text('Add task'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------

Future<String?> askText(BuildContext context, {required String title, String initial = '', bool multiline = false}) {
  final ctrl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 400,
        child: TextField(
          controller: ctrl,
          autofocus: true,
          minLines: multiline ? 3 : 1,
          maxLines: multiline ? 8 : 1,
          textCapitalization: TextCapitalization.sentences,
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('Save')),
      ],
    ),
  );
}

Future<void> addTaskDialog(BuildContext context, AppState state, String? conversationId) async {
  final ctrl = TextEditingController();
  DateTime? due;
  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) => AlertDialog(
        title: const Text('Add task'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: ctrl,
              autofocus: true,
              decoration: const InputDecoration(hintText: 'What needs doing?'),
              textCapitalization: TextCapitalization.sentences,
            ),
            const SizedBox(height: VSpace.md),
            OutlinedButton.icon(
              onPressed: () async {
                final now = DateTime.now();
                final d = await showDatePicker(
                  context: ctx,
                  firstDate: now.subtract(const Duration(days: 1)),
                  lastDate: now.add(const Duration(days: 365)),
                  initialDate: now,
                );
                if (d != null) setLocal(() => due = d);
              },
              icon: const Icon(Icons.event_outlined),
              label: Text(due == null ? 'Add due date' : formatDay(due!)),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
            onPressed: () {
              if (ctrl.text.trim().isNotEmpty) state.addTask(title: ctrl.text, conversationId: conversationId, due: due);
              Navigator.pop(ctx);
            },
            child: const Text('Add'),
          ),
        ],
      ),
    ),
  );
}
