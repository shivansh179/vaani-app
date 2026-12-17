import 'package:flutter/material.dart';

import '../app/copy.dart';
import '../app/format.dart';
import '../app/theme.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../widgets/common.dart';
import 'conversation_screen.dart';

class ProcessingScreen extends StatefulWidget {
  final String conversationId;
  const ProcessingScreen({super.key, required this.conversationId});

  @override
  State<ProcessingScreen> createState() => _ProcessingScreenState();
}

class _ProcessingScreenState extends State<ProcessingScreen> {
  bool _opened = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final c = AppScope.of(context).conversation(widget.conversationId);
    // When ready while this screen is open, go straight to the summary.
    // Also open it when only the summary failed: the transcript is still worth reading.
    if (c != null && (c.isReady || (c.stage == ProcessingStage.failed && c.transcript.isNotEmpty)) && !_opened) {
      _opened = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Navigator.of(
          context,
        ).pushReplacement(MaterialPageRoute(builder: (_) => ConversationScreen(conversationId: c.id, justFinished: true)));
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final c = state.conversation(widget.conversationId);
    if (c == null) return const Scaffold(body: Center(child: Text('This conversation was deleted')));

    final notify = state.notifyWhenReady.contains(c.id);
    return Scaffold(
      appBar: AppBar(title: const Text('Processing', style: VText.headline)),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: VSpace.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(c.title, style: VText.title),
              const SizedBox(height: VSpace.xs),
              Text(
                '${c.mode.label} · ${formatMinutes(c.length)} · ${formatDay(c.startedAt)}, ${formatTime(c.startedAt)}',
                style: VText.label.copyWith(color: VColors.n7, fontWeight: FontWeight.w400),
              ),
              const SizedBox(height: VSpace.xl),
              if (c.stage == ProcessingStage.failed) ...[
                VCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.error_outline, color: VColors.error),
                          SizedBox(width: VSpace.sm),
                          Text('Couldn\'t finish this one', style: VText.title),
                        ],
                      ),
                      const SizedBox(height: VSpace.sm),
                      Text(c.error ?? 'Something went wrong.', style: VText.body.copyWith(color: VColors.n7)),
                      const SizedBox(height: VSpace.lg),
                      FilledButton.icon(
                        onPressed: () => state.retry(c),
                        icon: const Icon(Icons.refresh),
                        label: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: VSpace.md),
              ] else
                VCard(
                  child: Column(
                    children: [
                      _Step(
                        icon: Icons.cloud_upload_outlined,
                        title: 'Uploading',
                        state: _stateFor(c.stage, ProcessingStage.uploading),
                      ),
                      _Step(icon: Icons.graphic_eq, title: 'Cleaning audio', state: _stateFor(c.stage, ProcessingStage.cleaning)),
                      _Step(
                        icon: Icons.notes,
                        title: 'Transcribing',
                        state: _stateFor(c.stage, ProcessingStage.transcribing),
                        progress: c.stage == ProcessingStage.transcribing ? c.transcribeProgress : null,
                        detail: c.stage == ProcessingStage.transcribing ? 'Detecting languages and who spoke when' : null,
                      ),
                      _Step(
                        icon: Icons.auto_awesome,
                        title: 'Summarising',
                        state: _stateFor(c.stage, ProcessingStage.summarising),
                        last: true,
                      ),
                      const Divider(),
                      const SizedBox(height: VSpace.md),
                      Row(
                        children: [
                          const Icon(Icons.schedule, size: 20, color: VColors.n7),
                          const SizedBox(width: VSpace.sm),
                          Text(_eta(c), style: VText.label.copyWith(fontWeight: FontWeight.w400)),
                        ],
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: VSpace.md),
              VCard(
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: const BoxDecoration(color: VColors.primaryContainer, shape: BoxShape.circle),
                      child: const Icon(Icons.notifications_none, color: VColors.primary),
                    ),
                    const SizedBox(width: VSpace.md),
                    const Expanded(child: Text('Tell me when it\'s ready', style: VText.body)),
                    Switch(
                      value: notify,
                      onChanged: (v) {
                        setState(() => v ? state.notifyWhenReady.add(c.id) : state.notifyWhenReady.remove(c.id));
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: VSpace.lg),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.lock_outline, size: 16, color: VColors.n7),
                  const SizedBox(width: 6),
                  Flexible(child: Text(Copy.audioPromise, style: VText.caption.copyWith(fontSize: 13))),
                ],
              ),
              const Spacer(),
              FilledButton(
                onPressed: () {
                  state.notifyWhenReady.add(c.id);
                  Navigator.of(context).popUntil((r) => r.isFirst);
                },
                child: const Text('Go to Home'),
              ),
              const SizedBox(height: VSpace.sm),
              Text('Processing continues while you use the app', style: VText.caption, textAlign: TextAlign.center),
              const SizedBox(height: VSpace.lg),
            ],
          ),
        ),
      ),
    );
  }

  /// Rough estimate: transcription runs at about 0.3x the recording length on the server.
  String _eta(Conversation c) {
    final total = c.length.inSeconds * 0.3 + 15;
    final left = switch (c.stage) {
      ProcessingStage.uploading || ProcessingStage.cleaning => total,
      ProcessingStage.transcribing => total * (1 - c.transcribeProgress),
      ProcessingStage.summarising => 10.0,
      _ => 0.0,
    };
    if (left <= 0) return 'Done';
    if (left < 60) return 'About ${left.ceil()} sec left';
    return 'About ${(left / 60).ceil()} min left';
  }

  _StepState _stateFor(ProcessingStage current, ProcessingStage step) {
    if (current == ProcessingStage.ready || current.index > step.index) return _StepState.done;
    if (current == step) return _StepState.active;
    return _StepState.pending;
  }
}

enum _StepState { pending, active, done }

class _Step extends StatelessWidget {
  final IconData icon;
  final String title;
  final _StepState state;
  final double? progress;
  final String? detail;
  final bool last;
  const _Step({required this.icon, required this.title, required this.state, this.progress, this.detail, this.last = false});

  @override
  Widget build(BuildContext context) {
    final active = state == _StepState.active;
    final done = state == _StepState.done;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: active ? VColors.primary : (done ? VColors.primaryContainer : VColors.n2),
                ),
                child: Icon(
                  done ? Icons.check : icon,
                  size: 20,
                  color: active ? VColors.onPrimary : (done ? VColors.primary : VColors.n5),
                ),
              ),
              if (!last)
                Expanded(
                  child: Container(width: 2, color: VColors.n3, margin: const EdgeInsets.symmetric(vertical: 4)),
                ),
            ],
          ),
          const SizedBox(width: VSpace.md),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: 6, bottom: last ? VSpace.md : VSpace.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: VText.body.copyWith(
                            fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                            color: active ? VColors.primary : (done ? VColors.n9 : VColors.n6),
                          ),
                        ),
                      ),
                      if (progress != null)
                        Text('${(progress! * 100).round()}%', style: VText.label.copyWith(color: VColors.primary)),
                    ],
                  ),
                  if (progress != null) ...[
                    const SizedBox(height: VSpace.sm),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(VRadius.pill),
                      child: LinearProgressIndicator(value: progress, minHeight: 8, backgroundColor: VColors.primaryContainer),
                    ),
                  ],
                  if (active && progress == null) ...[
                    const SizedBox(height: VSpace.sm),
                    const LinearProgressIndicator(minHeight: 4, backgroundColor: VColors.primaryContainer),
                  ],
                  if (detail != null) ...[
                    const SizedBox(height: VSpace.sm),
                    Text(detail!, style: VText.caption.copyWith(fontSize: 13)),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
