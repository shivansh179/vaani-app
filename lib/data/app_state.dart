import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';

import '../app/copy.dart';
import '../app/format.dart';
import '../services/api.dart';
import 'models.dart';
import 'plan.dart';
import 'serialization.dart';
import 'store.dart';

/// App-wide state. The Vaani server is the source of truth; a copy is cached on the
/// phone ([Store]) so the app opens instantly and still shows everything offline.
///
/// Edits are applied on screen straight away and then sent to the server; if that
/// fails, [onError] is told and the data is re-synced from the server.
class AppState extends ChangeNotifier {
  /// For widget tests: no server, no saving. Add data with [debugSeed].
  AppState.test({this.account}) : _store = null, _api = null {
    _people['me'] = Person(id: 'me', name: account?.name ?? '', isMe: true);
  }

  AppState._(this._store, this._api);

  /// Opens the saved copy, then refreshes from the server in the background.
  static Future<AppState> load(Store store, {Api? api}) async {
    final s = AppState._(store, api ?? Api());
    s._people['me'] = Person(id: 'me', name: '', isMe: true);
    final j = await store.read();
    if (j != null && j['schema'] == schemaVersion) s._restore(j);
    s._api!.token = s._token;
    await s._purgeOldAudio();
    if (s._token != null) {
      unawaited(s.refresh());
      for (final c in s._conversations.where((c) => !c.uploaded && c.stage == ProcessingStage.uploading)) {
        unawaited(s._upload(c));
      }
    }
    return s;
  }

  final Store? _store;
  final Api? _api;
  String? _token;
  Timer? _saveDebounce;
  Timer? _poll;

  Account? account;

  /// Signed in and finished setting up (name + privacy consent).
  bool get signedIn => (_token != null || _api == null) && (account?.isComplete ?? false);

  Plan get plan => account?.plan == 'pro' ? Plan.pro : Plan.free;

  /// Shown as a snackbar by the app.
  void Function(String message)? onError;

  /// Called when a conversation finishes processing (used for the in-app "ready" banner).
  void Function(Conversation c)? onReady;

  final Map<String, Person> _people = {};
  final List<Conversation> _conversations = [];
  final List<TaskItem> _tasks = [];
  final Set<String> notifyWhenReady = {};
  final Set<String> _pendingDeletes = {};
  int _idSeq = 0;

  String _newId(String prefix) => '${prefix}_${DateTime.now().microsecondsSinceEpoch}_${_idSeq++}';

  // ---------- Saving on the phone ----------

  bool _disposed = false;

  @override
  void notifyListeners() {
    if (_disposed) return; // a server reply can arrive after the app has closed
    super.notifyListeners();
    _scheduleSave();
    _schedulePoll();
  }

  void _scheduleSave() {
    if (_store == null) return;
    _saveDebounce?.cancel();
    _saveDebounce = Timer(const Duration(milliseconds: 400), () => _store.write(toJson()));
  }

  Map<String, dynamic> toJson() => {
    'schema': schemaVersion,
    'token': _token,
    'account': accountToJson(account),
    'people': [for (final p in _people.values) personToJson(p)],
    'conversations': [for (final c in _conversations) conversationToJson(c)],
    'tasks': [for (final t in _tasks) taskToJson(t)],
  };

  void _restore(Map<String, dynamic> j) {
    _token = j['token'] as String?;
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

  /// Keeps [Copy.audioPromise] true: audio on the phone older than the retention window is deleted.
  Future<void> _purgeOldAudio() async {
    final cutoff = DateTime.now().subtract(const Duration(days: Copy.audioRetentionDays));
    for (final c in _conversations.where((c) => c.audioPaths.isNotEmpty && c.uploaded && c.startedAt.isBefore(cutoff))) {
      await _deleteFiles(c.audioPaths);
      c.audioPaths = [];
    }
  }

  Future<void> _deleteFiles(List<String> paths) async {
    for (final p in paths) {
      try {
        await File(p).delete();
      } catch (_) {}
    }
  }

  // ---------- Server helpers ----------

  /// Runs a server call for an edit. On failure: tell the user, then re-sync.
  Future<T?> _sync<T>(Future<T> Function(Api api) call) async {
    final api = _api;
    if (api == null) return null;
    try {
      return await call(api);
    } on ApiException catch (e) {
      if (e.isAuth) {
        await _signedOutByServer();
      } else {
        onError?.call(e.message);
        unawaited(refresh());
      }
      return null;
    }
  }

  Future<void> _signedOutByServer() async {
    onError?.call('Your session has ended. Please sign in again.');
    await signOut();
  }

  /// Pulls the latest profile, conversations and tasks from the server.
  Future<void> refresh() async {
    final api = _api;
    if (api == null || _token == null) return;
    try {
      final results = await Future.wait([api.get('/v1/me'), api.get('/v1/conversations'), api.get('/v1/tasks')]);
      _applyAccount(results[0] as Map<String, dynamic>);
      final server = (results[1] as List).cast<Map<String, dynamic>>();
      final serverIds = server.map((j) => j['id'] as String).toSet();
      // Keep recordings that haven't reached the server yet.
      final localOnly = _conversations.where((c) => !c.uploaded && !serverIds.contains(c.id)).toList();
      final audio = {for (final c in _conversations) c.id: c.audioPaths};
      _conversations
        ..clear()
        ..addAll(localOnly);
      _people.removeWhere((id, _) => id.contains('~'));
      for (final j in server) {
        if (_pendingDeletes.contains(j['id'])) continue;
        _addFromServer(j, audioPaths: audio[j['id']]);
      }
      _tasks
        ..clear()
        ..addAll((results[2] as List).cast<Map<String, dynamic>>().map(taskFromServer));
      notifyListeners();
    } on ApiException catch (e) {
      if (e.isAuth) await _signedOutByServer();
      // Offline: keep showing the saved copy.
    }
  }

  void _applyAccount(Map<String, dynamic> u) {
    account = accountFromServer(u);
    me.name = account!.name;
  }

  Conversation _addFromServer(Map<String, dynamic> j, {List<String>? audioPaths}) {
    final (c, speakers) = conversationFromServer(j, myName: me.name);
    if (audioPaths != null) c.audioPaths = audioPaths;
    _people.removeWhere((id, _) => id.startsWith('${c.id}~'));
    for (final p in speakers) {
      _people[p.id] = p;
    }
    _conversations.removeWhere((x) => x.id == c.id);
    _conversations.add(c);
    return c;
  }

  // ---------- Sign-in ----------

  /// Asks the server to send a code. Returns the code itself when the server is a test
  /// server that doesn't send SMS (shown on screen so the app can be tried).
  Future<String?> requestOtp(String phone) async {
    final r = await _api!.post('/v1/auth/otp', {'phone': phone}) as Map<String, dynamic>;
    return r['dev_code'] as String?;
  }

  /// Verifies the code. Returns true if this is a returning user who has finished setup.
  Future<bool> verifyOtp(String phone, String code) async {
    final r = await _api!.post('/v1/auth/verify', {'phone': phone, 'code': code}) as Map<String, dynamic>;
    _token = r['token'] as String;
    _api.token = _token;
    _applyAccount(r['user'] as Map<String, dynamic>);
    if (account!.isComplete) {
      notifyListeners();
      unawaited(refresh());
      return true;
    }
    _scheduleSave();
    return false;
  }

  /// Saves name, default mode and privacy consent. Throws [ApiException] on failure.
  Future<void> completeOnboarding({required String name, required Mode defaultMode}) async {
    final api = _api;
    if (api == null) {
      account = Account(
        phone: account?.phone ?? '9876543210',
        name: name.trim(),
        defaultMode: defaultMode,
        consentAt: DateTime.now(),
      );
      me.name = account!.name;
      notifyListeners();
      return;
    }
    final u = await api.patch('/v1/me', {'name': name.trim(), 'default_mode': defaultMode.name, 'consent': true});
    _applyAccount(u as Map<String, dynamic>);
    notifyListeners();
    unawaited(refresh());
  }

  void renameMe(String name) {
    if (account == null || name.trim().length < 2) return;
    account!.name = name.trim();
    me.name = account!.name;
    for (final p in _people.values.where((p) => p.isMe && p.id.contains('~'))) {
      p.name = account!.name;
    }
    notifyListeners();
    _sync((api) => api.patch('/v1/me', {'name': name.trim()}));
  }

  void setDefaultMode(Mode m) {
    account?.defaultMode = m;
    notifyListeners();
    _sync((api) => api.patch('/v1/me', {'default_mode': m.name}));
  }

  /// Test server only: switch Free/Pro without paying.
  Future<void> setPlanForTesting(String plan) async {
    final u = await _sync((api) => api.patch('/v1/me', {'plan': plan}));
    if (u is Map<String, dynamic>) {
      _applyAccount(u);
      notifyListeners();
    }
  }

  /// Logs out on this phone. Conversations stay in the account on the server.
  Future<void> signOut() async {
    _poll?.cancel();
    _poll = null;
    for (final c in _conversations) {
      await _deleteFiles(c.audioPaths);
    }
    _conversations.clear();
    _tasks.clear();
    _pendingDeletes.clear();
    _people.removeWhere((id, _) => id != 'me');
    me.name = '';
    account = null;
    _token = null;
    _api?.token = null;
    notifyListeners();
  }

  /// Deletes the account and everything in it, on the server and this phone. Throws [ApiException].
  Future<void> deleteAccount() async {
    await _api?.delete('/v1/me');
    await signOut();
  }

  Future<void> deleteAllConversations() async {
    for (final c in _conversations) {
      await _deleteFiles(c.audioPaths);
    }
    _conversations.clear();
    _tasks.clear();
    _people.removeWhere((id, _) => id.contains('~'));
    notifyListeners();
    await _sync((api) => api.delete('/v1/conversations'));
  }

  // ---------- People ----------

  Person get me => _people['me']!;
  Person person(String id) => _people[id] ?? Person(id: id, name: 'Speaker');

  /// People the user has added when saving recordings (to pick again next time).
  List<Person> get contacts => _people.values.where((p) => !p.isMe && !p.id.contains('~')).toList();

  String addPerson(String name) {
    final id = _newId('p');
    _people[id] = Person(id: id, name: name.trim(), colorIndex: _people.length);
    notifyListeners();
    return id;
  }

  /// Renames a speaker in a conversation (ids look like `conversationId~S2`).
  void renamePerson(String id, String name) {
    final p = _people[id];
    if (p == null || name.trim().isEmpty) return;
    p.name = name.trim();
    notifyListeners();
    final i = id.indexOf('~');
    if (i < 0) return;
    final convId = id.substring(0, i), speaker = id.substring(i + 1);
    _sync(
      (api) => api.patch('/v1/conversations/$convId', {
        'speakers': [
          {'id': speaker, 'name': name.trim()},
        ],
      }),
    );
  }

  // ---------- Conversations ----------

  List<Conversation> get conversations =>
      List.unmodifiable(_conversations.toList()..sort((a, b) => b.startedAt.compareTo(a.startedAt)));

  Conversation? conversation(String id) {
    for (final c in _conversations) {
      if (c.id == id) return c;
    }
    return null;
  }

  void renameConversation(Conversation c, String title) {
    if (title.trim().isEmpty) return;
    c.title = title.trim();
    c.titleAuto = false;
    notifyListeners();
    if (c.uploaded) _sync((api) => api.patch('/v1/conversations/${c.id}', {'title': c.title}));
  }

  void setKeyPoints(Conversation c, List<String> points) {
    c.keyPoints = points;
    notifyListeners();
    _sync((api) => api.patch('/v1/conversations/${c.id}', {'key_points': points}));
  }

  void editLine(Conversation c, TranscriptLine line, String text) {
    if (text.trim().isEmpty) return;
    final index = c.transcript.indexOf(line);
    line.text = text.trim();
    line.lowConfidenceWord = null;
    notifyListeners();
    _sync(
      (api) => api.patch('/v1/conversations/${c.id}', {
        'lines': [
          {'index': index, 'text': line.text},
        ],
      }),
    );
  }

  /// Removes a conversation; returns a callback that undoes it.
  /// The server copy is deleted only after the undo window has passed.
  VoidCallback deleteConversation(Conversation c) {
    final removedTasks = _tasks.where((t) => t.conversationId == c.id).toList();
    _conversations.remove(c);
    _tasks.removeWhere((t) => t.conversationId == c.id);
    _pendingDeletes.add(c.id);
    notifyListeners();
    var undone = false;
    Timer(const Duration(seconds: 10), () {
      if (undone) return;
      _pendingDeletes.remove(c.id);
      _deleteFiles(c.audioPaths);
      if (c.uploaded) _sync((api) => api.delete('/v1/conversations/${c.id}'));
    });
    return () {
      undone = true;
      _pendingDeletes.remove(c.id);
      _conversations.add(c);
      _tasks.addAll(removedTasks);
      notifyListeners();
    };
  }

  /// Saves a finished recording and sends it to the server for transcription.
  Conversation saveRecording({
    required String title,
    required bool titleAuto,
    required Mode mode,
    required DateTime startedAt,
    required Duration length,
    required List<String> peopleIds,
    required List<Moment> moments,
    required List<String> audioPaths,
    required String micLabel,
    String spokenLanguage = '',
  }) {
    final c = Conversation(
      id: _newId('c'),
      title: title,
      mode: mode,
      startedAt: startedAt,
      length: length,
      language: 'Detecting…',
      peopleNames: [for (final id in peopleIds) person(id).name],
      moments: moments,
      audioPaths: audioPaths,
      stage: ProcessingStage.uploading,
      transcribeProgress: 0,
      uploaded: false,
      titleAuto: titleAuto,
      mic: micLabel,
      spokenLanguage: spokenLanguage,
    );
    _conversations.add(c);
    notifyListeners();
    unawaited(_upload(c));
    return c;
  }

  Future<void> _upload(Conversation c) async {
    final api = _api;
    if (api == null) return;
    c.stage = ProcessingStage.uploading;
    c.error = null;
    notifyListeners();
    try {
      final j = await api.upload('/v1/conversations', {
        'id': c.id,
        'title': c.title,
        'title_auto': c.titleAuto,
        'mode': c.mode.name,
        'started_at': c.startedAt.millisecondsSinceEpoch / 1000,
        'length_sec': c.length.inSeconds,
        'mic': c.mic,
        'spoken_language': c.spokenLanguage,
        'people': c.peopleNames,
        'moments': [
          for (final m in c.moments) {'at': m.at.inMilliseconds / 1000, 'label': m.label},
        ],
      }, c.audioPaths);
      if (_pendingDeletes.contains(c.id) || conversation(c.id) == null) return;
      _addFromServer(j as Map<String, dynamic>, audioPaths: c.audioPaths);
      notifyListeners();
    } on ApiException catch (e) {
      if (e.isAuth) return _signedOutByServer();
      c.stage = ProcessingStage.failed;
      c.error = e.isOffline
          ? 'Couldn\'t upload: no connection to the server. Your recording is safe on this phone. Tap Retry.'
          : e.message;
      notifyListeners();
    }
  }

  /// Tries again: re-uploads if the audio never reached the server, else re-runs processing.
  Future<void> retry(Conversation c) async {
    if (!c.uploaded) return _upload(c);
    c.stage = ProcessingStage.cleaning;
    c.error = null;
    c.transcribeProgress = 0;
    notifyListeners();
    final j = await _sync((api) => api.post('/v1/conversations/${c.id}/retry'));
    if (j is Map<String, dynamic>) {
      _addFromServer(j, audioPaths: c.audioPaths);
      notifyListeners();
    }
  }

  /// Asks the AI to write the summary again from the transcript.
  Future<void> regenerate(Conversation c) async {
    c.stage = ProcessingStage.summarising;
    notifyListeners();
    final j = await _sync((api) => api.post('/v1/conversations/${c.id}/regenerate'));
    if (j is Map<String, dynamic>) {
      _addFromServer(j, audioPaths: c.audioPaths);
      notifyListeners();
    }
  }

  /// Polls the server every 2 s while anything is processing there.
  void _schedulePoll() {
    final busy = _conversations.any((c) => c.uploaded && c.isProcessing);
    if (!busy || _api == null) {
      _poll?.cancel();
      _poll = null;
      return;
    }
    _poll ??= Timer.periodic(const Duration(seconds: 2), (_) => _pollOnce());
  }

  bool _polling = false;

  Future<void> _pollOnce() async {
    final api = _api;
    if (_polling || api == null) return;
    _polling = true;
    try {
      for (final c in _conversations.where((c) => c.uploaded && c.isProcessing).toList()) {
        final j = await api.get('/v1/conversations/${c.id}') as Map<String, dynamic>;
        if (_pendingDeletes.contains(c.id) || conversation(c.id) == null) continue;
        final updated = _addFromServer(j, audioPaths: c.audioPaths);
        if (updated.isReady) {
          final tasks = (await api.get('/v1/tasks') as List).cast<Map<String, dynamic>>();
          _tasks
            ..clear()
            ..addAll(tasks.map(taskFromServer));
          notifyListeners();
          onReady?.call(updated);
        } else {
          notifyListeners();
        }
      }
    } on ApiException catch (e) {
      if (e.isAuth) await _signedOutByServer();
      // Network blip: try again on the next tick.
    } finally {
      _polling = false;
    }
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
    _sync((api) => api.patch('/v1/tasks/${t.id}', {'done': t.done}));
  }

  void addTask({required String title, String? conversationId, DateTime? due}) {
    final t = TaskItem(id: _newId('t'), title: title.trim(), conversationId: conversationId, due: due);
    _tasks.add(t);
    notifyListeners();
    _sync(
      (api) => api.post('/v1/tasks', {
        'id': t.id,
        'title': t.title,
        'conversation_id': conversationId,
        'due': due == null
            ? null
            : '${due.year.toString().padLeft(4, '0')}-${due.month.toString().padLeft(2, '0')}-${due.day.toString().padLeft(2, '0')}',
      }),
    );
  }

  // ---------- Ask ----------

  /// Answers a question from the user's conversations. Throws [ApiException].
  Future<({String answer, List<(String, String)> sources})> ask(String question) async {
    final r = await _api!.post('/v1/ask', {'question': question}) as Map<String, dynamic>;
    return (
      answer: r['answer'] as String,
      sources: [for (final s in (r['sources'] as List).cast<Map<String, dynamic>>()) (s['id'] as String, s['title'] as String)],
    );
  }

  // ---------- Tests ----------

  @visibleForTesting
  void debugSeed({List<Person> people = const [], List<Conversation> conversations = const [], List<TaskItem> tasks = const []}) {
    for (final p in people.where((p) => !p.isMe)) {
      _people[p.id] = p;
    }
    _conversations.addAll(conversations);
    _tasks.addAll(tasks);
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _saveDebounce?.cancel();
    _poll?.cancel();
    super.dispose();
  }
}

/// Makes [AppState] available to the widget tree: `AppScope.of(context)`.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
  static AppState read(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
