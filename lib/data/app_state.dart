import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';

import '../app/copy.dart';
import '../app/format.dart';
import 'models.dart';
import 'plan.dart';
import 'sample_data.dart';
import 'serialization.dart';
import 'store.dart';

/// App-wide state, saved on the device through [Store] (no backend yet).
class AppState extends ChangeNotifier {
  /// In-memory state, used by tests. [seed] loads the sample story and signs in as Arjun.
  AppState({DateTime? now, bool seed = true, bool signedIn = true}) : _store = null {
    _people['me'] = Person(id: 'me', name: 'Arjun Shah', isMe: true);
    if (signedIn) account = Account(phone: '9876543210', name: 'Arjun Shah', consentAt: DateTime.now());
    if (seed) _addSample(now ?? DateTime.now());
  }

  AppState._persistent(this._store);

  /// Loads saved data (or starts fresh) and keeps it saved from then on.
  static Future<AppState> load(Store store) async {
    final s = AppState._persistent(store);
    s._people['me'] = Person(id: 'me', name: '', isMe: true);
    final j = await store.read();
    if (j != null) s._restore(j);
    await s._purgeOldAudio();
    for (final c in s._conversations.where((c) => !c.isReady && c.stage != ProcessingStage.failed)) {
      s._runPipeline(c); // resume anything that was processing when the app closed
    }
    return s;
  }

  final Store? _store;
  Timer? _saveDebounce;

  Account? account;
  bool get signedIn => account != null;

  Plan plan = Plan.free;

  // ---------- Persistence ----------

  @override
  void notifyListeners() {
    super.notifyListeners();
    _scheduleSave();
  }

  void _scheduleSave() {
    if (_store == null) return;
    _saveDebounce?.cancel();
    _saveDebounce = Timer(const Duration(milliseconds: 400), () => _store.write(toJson()));
  }

  Map<String, dynamic> toJson() => {
    'schema': schemaVersion,
    'account': accountToJson(account),
    'people': [for (final p in _people.values) personToJson(p)],
    'conversations': [for (final c in _conversations) conversationToJson(c)],
    'tasks': [for (final t in _tasks) taskToJson(t)],
  };

  void _restore(Map<String, dynamic> j) {
    account = accountFromJson(j['account']);
    for (final p in (j['people'] as List? ?? const []).cast<Map<String, dynamic>>()) {
      final person = personFromJson(p);
      _people[person.id] = person;
    }
    _conversations.addAll([
      for (final c in (j['conversations'] as List? ?? const []).cast<Map<String, dynamic>>()) conversationFromJson(c),
    ]);
    _tasks.addAll([for (final t in (j['tasks'] as List? ?? const []).cast<Map<String, dynamic>>()) taskFromJson(t)]);
    if (account != null) me.name = account!.name;
  }

  /// Makes [Copy.audioPromise] true: audio files older than the retention window are deleted.
  Future<void> _purgeOldAudio() async {
    final cutoff = DateTime.now().subtract(const Duration(days: Copy.audioRetentionDays));
    var changed = false;
    for (final c in _conversations.where((c) => c.audioPaths.isNotEmpty && c.startedAt.isBefore(cutoff))) {
      for (final p in c.audioPaths) {
        try {
          await File(p).delete();
        } catch (_) {}
      }
      c.audioPaths = [];
      changed = true;
    }
    if (changed) _scheduleSave();
  }

  // ---------- Account ----------

  void completeOnboarding({required String phone, required String name, required Mode defaultMode}) {
    account = Account(phone: phone, name: name.trim(), defaultMode: defaultMode, consentAt: DateTime.now());
    me.name = account!.name;
    notifyListeners();
  }

  void renameMe(String name) {
    if (account == null || name.trim().isEmpty) return;
    account!.name = name.trim();
    me.name = account!.name;
    notifyListeners();
  }

  /// Signs out and removes everything from this phone (there is no cloud copy yet).
  Future<void> signOutAndErase() async {
    await deleteAllConversations();
    _people.removeWhere((id, _) => id != 'me');
    me.name = '';
    account = null;
    notifyListeners();
  }

  Future<void> deleteAllConversations() async {
    for (final t in _pipelines.values) {
      t.cancel();
    }
    _pipelines.clear();
    for (final c in _conversations) {
      for (final p in c.audioPaths) {
        try {
          await File(p).delete();
        } catch (_) {}
      }
    }
    _conversations.clear();
    _tasks.clear();
    notifyListeners();
  }

  // ---------- Sample data (for demos) ----------

  bool get hasSampleData => _conversations.any((c) => SampleData.conversationIds.contains(c.id));

  void loadSampleData() {
    if (hasSampleData) return;
    _addSample(DateTime.now());
    notifyListeners();
  }

  void removeSampleData() {
    _conversations.removeWhere((c) => SampleData.conversationIds.contains(c.id));
    _tasks.removeWhere((t) => SampleData.conversationIds.contains(t.conversationId));
    _people.removeWhere((id, _) => SampleData.personIds.contains(id));
    notifyListeners();
  }

  void _addSample(DateTime now) {
    final data = SampleData.build(now);
    for (final p in data.people.where((p) => !p.isMe)) {
      _people[p.id] = p;
    }
    _conversations.addAll(data.conversations);
    _tasks.addAll(data.tasks);
  }

  /// Called when a conversation finishes processing (used for the in-app "ready" banner).
  void Function(Conversation c)? onReady;

  final Map<String, Person> _people = {};
  final List<Conversation> _conversations = [];
  final List<TaskItem> _tasks = [];
  final Set<String> notifyWhenReady = {};
  final Map<String, Timer> _pipelines = {};
  int _idSeq = 0;

  String _newId(String prefix) => '${prefix}_${DateTime.now().microsecondsSinceEpoch}_${_idSeq++}';

  Person get me => _people['me']!;
  Person person(String id) => _people[id] ?? Person(id: id, name: 'Unknown');
  List<Person> get contacts => _people.values.where((p) => !p.isMe).toList();

  List<Conversation> get conversations =>
      List.unmodifiable(_conversations.toList()..sort((a, b) => b.startedAt.compareTo(a.startedAt)));

  Conversation? conversation(String id) {
    for (final c in _conversations) {
      if (c.id == id) return c;
    }
    return null;
  }

  // ---------- Quota (single source of truth: "X of Y used · Z left") ----------

  double get usedHoursThisMonth {
    final now = DateTime.now();
    final secs = _conversations
        .where((c) => c.startedAt.year == now.year && c.startedAt.month == now.month)
        .fold<int>(0, (sum, c) => sum + c.length.inSeconds);
    return secs / 3600;
  }

  double get hoursLeft => (plan.monthlyHours - usedHoursThisMonth).clamp(0, plan.monthlyHours).toDouble();
  double get usedFraction => (usedHoursThisMonth / plan.monthlyHours).clamp(0, 1).toDouble();

  String get quotaLabel {
    final now = DateTime.now();
    final reset = DateTime(now.year, now.month + 1, 1);
    return '${formatHours(usedHoursThisMonth)} of ${formatHours(plan.monthlyHours)} hrs used · '
        '${formatHours(hoursLeft)} left · resets ${monthStart(reset)}';
  }

  // ---------- People ----------

  String addPerson(String name) {
    final id = _newId('p');
    _people[id] = Person(id: id, name: name.trim(), colorIndex: _people.length);
    notifyListeners();
    return id;
  }

  void renamePerson(String id, String name) {
    final p = _people[id];
    if (p == null || name.trim().isEmpty) return;
    p.name = name.trim();
    notifyListeners();
  }

  // ---------- Tasks ----------

  List<TaskItem> tasksFor(String conversationId) =>
      _tasks.where((t) => t.conversationId == conversationId).toList()..sort(_taskOrder);

  List<TaskItem> get openTasks => _tasks.where((t) => !t.done).toList()..sort(_taskOrder);
  List<TaskItem> get doneTasks => _tasks.where((t) => t.done).toList();

  int get dueTodayCount {
    final now = DateTime.now();
    return openTasks.where((t) => t.due != null && (isSameDay(t.due!, now) || t.due!.isBefore(now))).length;
  }

  static int _taskOrder(TaskItem a, TaskItem b) {
    if (a.done != b.done) return a.done ? 1 : -1;
    if (a.due == null && b.due == null) return 0;
    if (a.due == null) return 1;
    if (b.due == null) return -1;
    return a.due!.compareTo(b.due!);
  }

  void toggleTask(TaskItem t) {
    t.done = !t.done;
    notifyListeners();
  }

  void addTask({required String title, String? conversationId, DateTime? due}) {
    _tasks.add(TaskItem(id: _newId('t'), title: title.trim(), conversationId: conversationId, due: due));
    notifyListeners();
  }

  // ---------- Conversations ----------

  void touch() => notifyListeners();

  /// Removes a conversation; returns a callback that undoes it.
  VoidCallback deleteConversation(Conversation c) {
    final removedTasks = _tasks.where((t) => t.conversationId == c.id).toList();
    _conversations.remove(c);
    _tasks.removeWhere((t) => t.conversationId == c.id);
    _pipelines.remove(c.id)?.cancel();
    notifyListeners();
    var undone = false;
    // Audio is removed once the undo window has passed, so it never lingers on the phone.
    Timer(const Duration(seconds: 10), () {
      if (undone) return;
      for (final p in c.audioPaths) {
        File(p).delete().catchError((_) => File(p));
      }
    });
    return () {
      undone = true;
      _conversations.add(c);
      _tasks.addAll(removedTasks);
      if (!c.isReady && c.stage != ProcessingStage.failed) _runPipeline(c);
      notifyListeners();
    };
  }

  Conversation saveRecording({
    required String title,
    required Mode mode,
    required DateTime startedAt,
    required Duration length,
    required List<String> peopleIds,
    required List<Moment> moments,
    required List<String> audioPaths,
    required String micLabel,
  }) {
    final c = Conversation(
      id: _newId('c'),
      title: title,
      mode: mode,
      startedAt: startedAt,
      length: length,
      language: 'Auto-detect',
      peopleIds: {...peopleIds, 'me'}.toList(),
      moments: moments,
      audioPaths: audioPaths,
      stage: ProcessingStage.cleaning,
      transcribeProgress: 0,
      isDemo: true,
    );
    _micLabels[c.id] = micLabel;
    _conversations.add(c);
    notifyListeners();
    _runPipeline(c);
    return c;
  }

  final Map<String, String> _micLabels = {};

  /// Simulated processing pipeline. Replace with real speech-to-text + LLM calls.
  void _runPipeline(Conversation c) {
    _pipelines[c.id]?.cancel();
    c.stage = ProcessingStage.cleaning;
    c.transcribeProgress = 0;
    var ticks = 0;
    _pipelines[c.id] = Timer.periodic(const Duration(milliseconds: 200), (timer) {
      ticks++;
      if (c.stage == ProcessingStage.cleaning && ticks >= 8) {
        c.stage = ProcessingStage.transcribing;
      } else if (c.stage == ProcessingStage.transcribing) {
        c.transcribeProgress = (c.transcribeProgress + 0.05).clamp(0, 1);
        if (c.transcribeProgress >= 1) c.stage = ProcessingStage.summarising;
      } else if (c.stage == ProcessingStage.summarising && ticks >= 8 + 20 + 10) {
        _fillDemoResult(c);
        c.stage = ProcessingStage.ready;
        timer.cancel();
        _pipelines.remove(c.id);
        notifyListeners();
        onReady?.call(c);
        return;
      }
      notifyListeners();
    });
  }

  void retry(Conversation c) => _runPipeline(c);

  void _fillDemoResult(Conversation c) {
    final mic = _micLabels[c.id] ?? 'Phone mic';
    c.keyPoints = [
      Copy.demoNotice,
      'Recorded ${formatMinutes(c.length)} on $mic',
      for (final m in c.moments) 'Marked at ${formatTimecode(m.at)}: ${m.label}',
    ];
    c.decisions = [];
    c.transcript = [
      TranscriptLine(
        speakerId: 'me',
        at: Duration.zero,
        text: 'The transcript will appear here once speech-to-text is connected.',
      ),
    ];
  }

  @override
  void dispose() {
    _saveDebounce?.cancel();
    for (final t in _pipelines.values) {
      t.cancel();
    }
    super.dispose();
  }
}

/// Makes [AppState] available to the widget tree: `AppScope.of(context)`.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
  static AppState read(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
