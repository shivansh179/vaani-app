import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../app/copy.dart';
import '../app/format.dart';
import '../app/theme.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../services/background_recording.dart';
import '../widgets/common.dart';
import 'processing_screen.dart';

enum _Phase { starting, denied, recording, paused, finishing }

class RecordingScreen extends StatefulWidget {
  const RecordingScreen({super.key});

  @override
  State<RecordingScreen> createState() => _RecordingScreenState();
}

class _RecordingScreenState extends State<RecordingScreen> {
  final _rec = AudioRecorder();
  final _watch = Stopwatch();
  final List<String> _segments = [];
  final List<Moment> _moments = [];
  final List<double> _levels = [];
  StreamSubscription<Amplitude>? _ampSub;
  Timer? _ticker;

  _Phase _phase = _Phase.starting;
  Mode _mode = Mode.general;
  InputDevice? _device;
  String _deviceLabel = 'Phone mic';
  bool _noticeShared = false;
  late final DateTime _startedAt = DateTime.now();
  bool _saved = false;
  bool _stopping = false;

  Duration get _elapsed => _watch.elapsed;

  @override
  void initState() {
    super.initState();
    _mode = AppScope.read(context).account?.defaultMode ?? Mode.general;
    _begin();
  }

  /// Keeps the Android "Recording" notification in sync (lets recording continue in the background).
  void _syncBackground() {
    BackgroundRecording.update(title: '${_mode.label} conversation', elapsed: _elapsed, paused: _phase != _Phase.recording);
  }

  Future<void> _begin() async {
    setState(() => _phase = _Phase.starting);
    final ok = await _rec.hasPermission();
    if (!mounted) return;
    if (!ok) {
      setState(() => _phase = _Phase.denied);
      return;
    }
    try {
      await _startSegment();
    } catch (e) {
      if (!mounted) return;
      setState(() => _phase = _Phase.denied);
      return;
    }
    await BackgroundRecording.requestNotificationPermission();
    _watch.start();
    _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (mounted) setState(() {});
    });
    setState(() => _phase = _Phase.recording);
    _syncBackground();
  }

  Future<void> _startSegment() async {
    final dir = await getApplicationDocumentsDirectory();
    final path = '${dir.path}/rec_${_startedAt.millisecondsSinceEpoch}_${_segments.length}.m4a';
    await _rec.start(
      RecordConfig(encoder: AudioEncoder.aacLc, device: _device, noiseSuppress: true),
      path: path,
    );
    _segments.add(path);
    _ampSub?.cancel();
    _ampSub = _rec.onAmplitudeChanged(const Duration(milliseconds: 120)).listen((a) {
      // dBFS (-160..0) → 0..1 bar height
      final v = ((a.current + 50) / 50).clamp(0.06, 1.0);
      _levels.add(v);
      if (_levels.length > 64) _levels.removeAt(0);
    });
  }

  Future<void> _togglePause() async {
    HapticFeedback.selectionClick();
    if (_phase == _Phase.recording) {
      await _rec.pause();
      _watch.stop();
      setState(() => _phase = _Phase.paused);
    } else if (_phase == _Phase.paused) {
      await _rec.resume();
      _watch.start();
      setState(() => _phase = _Phase.recording);
    }
    _syncBackground();
  }

  void _mark() {
    HapticFeedback.mediumImpact();
    final m = Moment(at: _elapsed, label: 'Marked moment ${_moments.length + 1}');
    setState(() => _moments.add(m));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Marked ${formatTimecode(m.at)}'),
          persist: false,
          action: SnackBarAction(label: 'Add label', onPressed: () => _labelMoment(m)),
        ),
      );
  }

  Future<void> _labelMoment(Moment m) async {
    final label = await _askText(context, title: 'Label this moment', initial: '', hint: 'e.g. Pricing discussed');
    if (label != null && label.isNotEmpty) setState(() => m.label = label);
  }

  Future<void> _shareNotice() async {
    await Clipboard.setData(const ClipboardData(text: Copy.recordingNotice));
    if (!mounted) return;
    setState(() => _noticeShared = true);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Notice copied — paste it in your chat or read it out')));
  }

  Future<void> _pickMic() async {
    List<InputDevice> devices = [];
    try {
      devices = await _rec.listInputDevices();
    } catch (_) {}
    if (!mounted) return;
    final picked = await showModalBottomSheet<InputDevice?>(
      context: context,
      builder: (ctx) => _MicSheet(devices: devices, selectedId: _device?.id),
    );
    if (picked == null || picked.id == _device?.id) return;
    // The recorder can't switch input mid-file, so continue in a new segment.
    final wasPaused = _phase == _Phase.paused;
    if (!wasPaused) await _rec.pause();
    await _rec.stop(); // the foreground service keeps running while we switch input
    _device = picked;
    _deviceLabel = _MicSheet.friendlyLabel(picked);
    await _startSegment();
    if (wasPaused) await _rec.pause();
    if (mounted) setState(() {});
  }

  /// '' = detect automatically, 'en' = English, 'hi' = Hindi / Hinglish.
  String _language = '';

  static String _languageLabel(String code) => switch (code) {
    'en' => 'English',
    'hi' => 'Hindi',
    _ => 'Auto',
  };

  Future<void> _pickLanguage() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(VSpace.xl, 0, VSpace.xl, VSpace.sm),
              child: Align(alignment: Alignment.centerLeft, child: Text('Spoken language', style: VText.title)),
            ),
            for (final (code, label, hint) in const [
              ('', 'Auto-detect', 'Best when you are not sure'),
              ('hi', 'Hindi / Hinglish', 'Written in Hindi script'),
              ('en', 'English', 'Written in English'),
            ])
              ListTile(
                title: Text(label, style: VText.body),
                subtitle: Text(hint, style: VText.caption),
                trailing: code == _language ? const Icon(Icons.check, color: VColors.primary) : null,
                onTap: () => Navigator.pop(ctx, code),
              ),
          ],
        ),
      ),
    );
    if (picked != null && mounted) setState(() => _language = picked);
  }

  Future<void> _pickMode() async {
    final m = await showModalBottomSheet<Mode>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(VSpace.xl, 0, VSpace.xl, VSpace.sm),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('Mode', style: VText.title),
              ),
            ),
            for (final mode in Mode.values)
              ListTile(
                leading: Icon(mode.icon, color: VColors.primary),
                title: Text(mode.label, style: VText.body),
                trailing: mode == _mode ? const Icon(Icons.check, color: VColors.primary) : null,
                onTap: () => Navigator.pop(ctx, mode),
              ),
            const SizedBox(height: VSpace.md),
          ],
        ),
      ),
    );
    if (m != null) {
      setState(() => _mode = m);
      _syncBackground();
    }
  }

  Future<void> _stop() async {
    if (_phase == _Phase.recording) {
      await _rec.pause();
      _watch.stop();
      setState(() => _phase = _Phase.paused);
      _syncBackground();
    }
    if (!mounted) return;
    setState(() => _stopping = true);
    final result = await showModalBottomSheet<_SaveResult>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      builder: (ctx) => _SaveSheet(length: _elapsed, startedAt: _startedAt, initialMode: _mode),
    );
    if (mounted) setState(() => _stopping = false);
    if (!mounted || result == null) return;

    switch (result.action) {
      case _SaveAction.resume:
        await _togglePause();
      case _SaveAction.discard:
        await _discard();
      case _SaveAction.save:
        await _save(result);
    }
  }

  Future<void> _save(_SaveResult r) async {
    setState(() => _phase = _Phase.finishing);
    await _rec.stop();
    await BackgroundRecording.stop();
    _saved = true;
    if (!mounted) return;
    final state = AppScope.read(context);
    final c = state.saveRecording(
      title: r.title,
      titleAuto: r.titleAuto,
      mode: r.mode,
      startedAt: _startedAt,
      length: _elapsed,
      peopleIds: r.peopleIds,
      moments: _moments,
      audioPaths: List.of(_segments),
      micLabel: _deviceLabel,
      spokenLanguage: _language,
    );
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => ProcessingScreen(conversationId: c.id)));
  }

  Future<void> _discard() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Discard this recording?'),
        content: Text('${formatTimecode(_elapsed)} of audio will be deleted from this phone. This can\'t be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep recording')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: VColors.error),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (ok != true) {
      if (_phase == _Phase.paused) await _togglePause();
      return;
    }
    setState(() => _phase = _Phase.finishing);
    await _rec.stop();
    await BackgroundRecording.stop();
    await _deleteSegments();
    _saved = true;
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    messenger.showSnackBar(const SnackBar(content: Text('Recording discarded')));
  }

  Future<void> _deleteSegments() async {
    for (final p in _segments) {
      try {
        await File(p).delete();
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _ampSub?.cancel();
    if (!_saved) {
      _rec.stop().whenComplete(_deleteSegments);
      BackgroundRecording.stop();
    }
    _rec.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_phase == _Phase.denied) return _PermissionDenied(onRetry: _begin);
    final live = _phase == _Phase.recording;

    return PopScope(
      canPop: _phase == _Phase.starting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && (_phase == _Phase.recording || _phase == _Phase.paused)) _stop();
      },
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: VSpace.lg),
            child: Column(
              children: [
                const SizedBox(height: VSpace.md),
                _StatusPill(live: live, starting: _phase == _Phase.starting, stopped: _stopping),
                const SizedBox(height: VSpace.xl),
                Wrap(
                  spacing: VSpace.sm,
                  runSpacing: VSpace.sm,
                  alignment: WrapAlignment.center,
                  children: [
                    _ChipButton(icon: _mode.icon, label: _mode.label, onTap: _pickMode),
                    _ChipButton(icon: Icons.translate, label: _languageLabel(_language), onTap: _pickLanguage),
                    _ChipButton(icon: Icons.mic_none, label: _deviceLabel, onTap: _phase == _Phase.starting ? null : _pickMic),
                  ],
                ),
                const SizedBox(height: VSpace.xl),
                Text(
                  formatTimecode(_elapsed),
                  style: const TextStyle(
                    fontSize: 64,
                    fontWeight: FontWeight.w700,
                    height: 1.1,
                    color: VColors.n9,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: VSpace.xl),
                SizedBox(
                  height: 96,
                  width: double.infinity,
                  child: CustomPaint(painter: _WavePainter(List.of(_levels), live ? VColors.recording : VColors.n4)),
                ),
                const SizedBox(height: VSpace.xl),
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.zero,
                    children: [
                      if (_moments.isNotEmpty)
                        VCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Marked moments', style: VText.label.copyWith(color: VColors.n7)),
                              const SizedBox(height: VSpace.sm),
                              for (final m in _moments)
                                InkWell(
                                  onTap: () => _labelMoment(m),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 6),
                                    child: Row(
                                      children: [
                                        const Icon(Icons.bookmark_border, color: VColors.primary, size: 22),
                                        const SizedBox(width: VSpace.md),
                                        Expanded(child: Text('${formatTimecode(m.at)} · ${m.label}', style: VText.body)),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      const SizedBox(height: VSpace.md),
                      _NoticeCard(shared: _noticeShared, onShare: _shareNotice),
                    ],
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _RoundControl(
                      icon: live ? Icons.pause : Icons.play_arrow,
                      label: live ? 'Pause' : 'Resume',
                      onTap: _phase == _Phase.recording || _phase == _Phase.paused ? _togglePause : null,
                    ),
                    _StopButton(onTap: _phase == _Phase.recording || _phase == _Phase.paused ? _stop : null),
                    _RoundControl(icon: Icons.bookmark_add_outlined, label: 'Mark', onTap: live ? _mark : null),
                  ],
                ),
                const SizedBox(height: VSpace.md),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.lock_outline, size: 16, color: VColors.n7),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(Copy.audioPromise, style: VText.caption.copyWith(fontSize: 13), textAlign: TextAlign.center),
                    ),
                  ],
                ),
                const SizedBox(height: VSpace.md),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------

class _StatusPill extends StatelessWidget {
  final bool live;
  final bool starting;
  final bool stopped;
  const _StatusPill({required this.live, required this.starting, this.stopped = false});

  @override
  Widget build(BuildContext context) {
    final label = starting ? 'Starting…' : (stopped ? 'Stopped' : (live ? 'Recording' : 'Paused'));
    final fg = live ? VColors.recording : VColors.n7;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        decoration: BoxDecoration(
          color: live ? VColors.recordingContainer : VColors.n2,
          borderRadius: BorderRadius.circular(VRadius.pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Text(label, style: VText.label.copyWith(color: fg, fontSize: 16)),
          ],
        ),
      ),
    );
  }
}

class _ChipButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  const _ChipButton({required this.icon, required this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: VColors.n0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(VRadius.chip),
        side: const BorderSide(color: VColors.n3),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(VRadius.chip),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: VColors.primary),
              const SizedBox(width: 6),
              Text(label, style: VText.label),
              if (onTap != null) ...[const SizedBox(width: 2), const Icon(Icons.expand_more, size: 18, color: VColors.n6)],
            ],
          ),
        ),
      ),
    );
  }
}

class _NoticeCard extends StatelessWidget {
  final bool shared;
  final VoidCallback onShare;
  const _NoticeCard({required this.shared, required this.onShare});

  @override
  Widget build(BuildContext context) {
    // Stays visible for the whole recording so consent state is always clear.
    return Container(
      padding: const EdgeInsets.fromLTRB(VSpace.lg, VSpace.sm, VSpace.sm, VSpace.sm),
      decoration: BoxDecoration(
        color: shared ? const Color(0xFFDCFCE7) : VColors.infoContainer,
        borderRadius: BorderRadius.circular(VRadius.card),
      ),
      child: Row(
        children: [
          Icon(shared ? Icons.check_circle_outline : Icons.info_outline, color: shared ? VColors.success : VColors.info),
          const SizedBox(width: VSpace.md),
          Expanded(
            child: Text(
              shared ? 'Recording notice shared' : 'Let everyone know they\'re being recorded.',
              style: VText.label.copyWith(fontWeight: FontWeight.w400),
            ),
          ),
          TextButton(
            onPressed: onShare,
            style: TextButton.styleFrom(foregroundColor: shared ? VColors.success : VColors.info),
            child: Text(shared ? 'Copy again' : 'Share notice'),
          ),
        ],
      ),
    );
  }
}

class _RoundControl extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  const _RoundControl({required this.icon, required this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Column(
      children: [
        const SizedBox(height: 14),
        Material(
          color: enabled ? VColors.primaryContainer : VColors.n2,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(width: 60, height: 60, child: Icon(icon, color: enabled ? VColors.primary : VColors.n5, size: 28)),
          ),
        ),
        const SizedBox(height: 8),
        Text(label, style: VText.label.copyWith(color: enabled ? VColors.n9 : VColors.n5)),
      ],
    );
  }
}

class _StopButton extends StatelessWidget {
  final VoidCallback? onTap;
  const _StopButton({this.onTap});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Semantics(
          button: true,
          label: 'Stop recording',
          child: GestureDetector(
            onTap: onTap,
            child: Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(shape: BoxShape.circle, color: VColors.recording.withValues(alpha: 0.15)),
              alignment: Alignment.center,
              child: Container(
                width: 72,
                height: 72,
                decoration: const BoxDecoration(shape: BoxShape.circle, color: VColors.recording),
                alignment: Alignment.center,
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(color: VColors.n0, borderRadius: BorderRadius.circular(5)),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        const Text('Stop', style: VText.label),
      ],
    );
  }
}

class _WavePainter extends CustomPainter {
  final List<double> levels;
  final Color color;
  _WavePainter(this.levels, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    const bars = 64;
    final step = size.width / bars;
    final paint = Paint()
      ..strokeWidth = math.max(2, step * 0.45)
      ..strokeCap = StrokeCap.round;
    final mid = size.height / 2;
    for (var i = 0; i < bars; i++) {
      final idx = levels.length - bars + i;
      final v = idx >= 0 ? levels[idx] : 0.06;
      final h = math.max(3.0, v * size.height);
      paint.color = color.withValues(alpha: idx >= 0 ? 0.45 + v * 0.55 : 0.25);
      final x = i * step + step / 2;
      canvas.drawLine(Offset(x, mid - h / 2), Offset(x, mid + h / 2), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _WavePainter old) => true;
}

class _PermissionDenied extends StatelessWidget {
  final VoidCallback onRetry;
  const _PermissionDenied({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final android = Platform.isAndroid;
    return Scaffold(
      appBar: AppBar(leading: const CloseButton()),
      body: Padding(
        padding: const EdgeInsets.all(VSpace.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.mic_off_outlined, size: 48, color: VColors.primary),
            const SizedBox(height: VSpace.lg),
            const Text('${Copy.appName} needs your microphone', style: VText.title),
            const SizedBox(height: VSpace.sm),
            Text('To record, allow microphone access:', style: VText.body.copyWith(color: VColors.n7)),
            const SizedBox(height: VSpace.md),
            Bullet(android ? 'Open Settings → Apps → ${Copy.appName}' : 'Open Settings → ${Copy.appName}'),
            Bullet(android ? 'Permissions → Microphone → Allow' : 'Turn on Microphone'),
            const Spacer(),
            FilledButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------

class _MicSheet extends StatelessWidget {
  final List<InputDevice> devices;
  final String? selectedId;
  const _MicSheet({required this.devices, this.selectedId});

  static String friendlyLabel(InputDevice d) {
    final l = d.label.toLowerCase();
    if (l.contains('bluetooth') || l.contains('sco') || l.contains('bt')) return 'Bluetooth';
    if (l.contains('wired') || l.contains('headset') || l.contains('usb')) return 'Headset';
    return 'Phone mic';
  }

  static IconData _icon(InputDevice d) => switch (friendlyLabel(d)) {
    'Bluetooth' => Icons.bluetooth,
    'Headset' => Icons.headset_mic_outlined,
    _ => Icons.mic_none,
  };

  @override
  Widget build(BuildContext context) {
    final selected = selectedId ?? (devices.isNotEmpty ? devices.first.id : null);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(VSpace.xl, 0, VSpace.xl, VSpace.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Microphone', style: VText.title),
            const SizedBox(height: VSpace.lg),
            if (devices.isEmpty)
              Text('Only the phone mic is available.', style: VText.body.copyWith(color: VColors.n7))
            else
              Card(
                child: Column(
                  children: [
                    for (var i = 0; i < devices.length; i++) ...[
                      if (i > 0) const Divider(),
                      ListTile(
                        leading: Icon(_icon(devices[i]), color: VColors.primary),
                        title: Text(friendlyLabel(devices[i]), style: VText.body.copyWith(fontWeight: FontWeight.w600)),
                        subtitle: Text(devices[i].label, style: VText.caption, maxLines: 2),
                        trailing: Icon(
                          devices[i].id == selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                          color: devices[i].id == selected ? VColors.primary : VColors.n6,
                        ),
                        onTap: () => Navigator.pop(context, devices[i]),
                      ),
                    ],
                  ],
                ),
              ),
            const SizedBox(height: VSpace.md),
            Container(
              padding: const EdgeInsets.all(VSpace.lg),
              decoration: BoxDecoration(color: VColors.n2, borderRadius: BorderRadius.circular(VRadius.card)),
              child: const Row(
                children: [
                  Icon(Icons.lightbulb_outline, color: VColors.primary),
                  SizedBox(width: VSpace.md),
                  Expanded(child: Text('Keep the phone between speakers for best results', style: VText.label)),
                ],
              ),
            ),
            const SizedBox(height: VSpace.lg),
            FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------

enum _SaveAction { save, discard, resume }

class _SaveResult {
  final _SaveAction action;
  final String title;
  final Mode mode;
  final List<String> peopleIds;

  /// True when the user kept the suggested title (the AI may then write a better one).
  final bool titleAuto;
  _SaveResult(this.action, {this.title = '', this.mode = Mode.general, this.peopleIds = const [], this.titleAuto = true});
}

class _SaveSheet extends StatefulWidget {
  final Duration length;
  final DateTime startedAt;
  final Mode initialMode;
  const _SaveSheet({required this.length, required this.startedAt, required this.initialMode});

  @override
  State<_SaveSheet> createState() => _SaveSheetState();
}

class _SaveSheetState extends State<_SaveSheet> {
  late Mode _mode = widget.initialMode;
  late final _title = TextEditingController(text: _suggestTitle(widget.initialMode));
  bool _titleEdited = false;
  final List<String> _people = [];

  String _suggestTitle(Mode m) {
    final kind = switch (m) {
      Mode.sales => 'Client call',
      Mode.doctor => 'Doctor visit',
      Mode.student => 'Class notes',
      Mode.business => 'Business call',
      Mode.general => 'Conversation',
    };
    return '$kind · ${formatTime(widget.startedAt)}';
  }

  Future<void> _addPerson() async {
    final state = AppScope.read(context);
    final choice = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(VSpace.xl, 0, VSpace.xl, VSpace.sm),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Who was there?', style: VText.title),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.person_add_alt, color: VColors.primary),
                title: const Text('Someone new'),
                onTap: () async {
                  final name = await _askText(ctx, title: 'Add person', hint: 'Name');
                  if (name != null && name.isNotEmpty && ctx.mounted) Navigator.pop(ctx, state.addPerson(name));
                },
              ),
              for (final p in state.contacts.where((p) => !_people.contains(p.id)))
                ListTile(
                  leading: PersonAvatar(p, size: 36),
                  title: Text(p.name),
                  subtitle: p.org == null ? null : Text(p.org!),
                  onTap: () => Navigator.pop(ctx, p.id),
                ),
              const SizedBox(height: VSpace.md),
            ],
          ),
        ),
      ),
    );
    if (choice != null) setState(() => _people.add(choice));
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(VSpace.xl, 0, VSpace.xl, VSpace.md + MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(child: Text('Save conversation', style: VText.title)),
                  TagChip(formatTimecode(widget.length), strong: false),
                ],
              ),
              const SizedBox(height: VSpace.lg),
              Text('Title', style: VText.label.copyWith(color: VColors.n7)),
              const SizedBox(height: VSpace.sm),
              TextField(
                controller: _title,
                style: VText.body,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (_) => _titleEdited = true,
              ),
              const SizedBox(height: VSpace.xs),
              Text('✦ Suggested · tap to edit', style: VText.caption),
              const SizedBox(height: VSpace.lg),
              Text('Mode', style: VText.label.copyWith(color: VColors.n7)),
              const SizedBox(height: VSpace.sm),
              Wrap(
                spacing: VSpace.sm,
                runSpacing: VSpace.sm,
                children: [
                  for (final m in Mode.values)
                    ChoiceChip(
                      label: Text(m.label),
                      selected: m == _mode,
                      onSelected: (_) => setState(() {
                        _mode = m;
                        if (!_titleEdited) _title.text = _suggestTitle(m);
                      }),
                      selectedColor: VColors.primaryContainer,
                      labelStyle: VText.label.copyWith(color: m == _mode ? VColors.primary : VColors.n8),
                      shape: const StadiumBorder(side: BorderSide(color: VColors.n3)),
                    ),
                ],
              ),
              const SizedBox(height: VSpace.lg),
              Text('People', style: VText.label.copyWith(color: VColors.n7)),
              const SizedBox(height: VSpace.sm),
              Wrap(
                spacing: VSpace.sm,
                runSpacing: VSpace.sm,
                children: [
                  for (final id in _people)
                    InputChip(
                      avatar: PersonAvatar(state.person(id), size: 28),
                      label: Text(state.person(id).name),
                      onDeleted: () => setState(() => _people.remove(id)),
                      shape: const StadiumBorder(side: BorderSide(color: VColors.n3)),
                    ),
                  ActionChip(
                    avatar: const Icon(Icons.add, size: 18),
                    label: const Text('Add'),
                    onPressed: _addPerson,
                    shape: const StadiumBorder(side: BorderSide(color: VColors.n4)),
                  ),
                ],
              ),
              const SizedBox(height: VSpace.xl),
              FilledButton(
                onPressed: () => Navigator.pop(
                  context,
                  _SaveResult(
                    _SaveAction.save,
                    title: _title.text.trim().isEmpty ? _suggestTitle(_mode) : _title.text.trim(),
                    titleAuto: !_titleEdited || _title.text.trim().isEmpty,
                    mode: _mode,
                    peopleIds: _people,
                  ),
                ),
                child: const Text('Save conversation'),
              ),
              const SizedBox(height: VSpace.sm),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton.icon(
                    onPressed: () => Navigator.pop(context, _SaveResult(_SaveAction.resume)),
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Keep recording'),
                  ),
                  TextButton.icon(
                    onPressed: () => Navigator.pop(context, _SaveResult(_SaveAction.discard)),
                    style: TextButton.styleFrom(foregroundColor: VColors.error),
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Discard'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<String?> _askText(BuildContext context, {required String title, String initial = '', String? hint}) {
  final ctrl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        decoration: InputDecoration(hintText: hint),
        textCapitalization: TextCapitalization.sentences,
        onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('Save')),
      ],
    ),
  );
}
