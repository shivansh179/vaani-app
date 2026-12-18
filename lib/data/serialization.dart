import 'models.dart';

/// JSON (de)serialisation for on-device storage. Keep in sync with models.dart.
const schemaVersion = 2;

T _enum<T extends Enum>(List<T> values, Object? name, T fallback) =>
    values.firstWhere((v) => v.name == name, orElse: () => fallback);

Duration _dur(Object? ms) => Duration(milliseconds: (ms as num?)?.toInt() ?? 0);
DateTime? _date(Object? s) => s == null ? null : DateTime.tryParse(s as String);
List<String> _strings(Object? l) => (l as List? ?? const []).map((e) => e as String).toList();

Map<String, dynamic> personToJson(Person p) => {
  'id': p.id,
  'name': p.name,
  'org': p.org,
  'isMe': p.isMe,
  'colorIndex': p.colorIndex,
};

Person personFromJson(Map<String, dynamic> j) => Person(
  id: j['id'] as String,
  name: j['name'] as String,
  org: j['org'] as String?,
  isMe: j['isMe'] as bool? ?? false,
  colorIndex: (j['colorIndex'] as num?)?.toInt() ?? 0,
);

Map<String, dynamic> taskToJson(TaskItem t) => {
  'id': t.id,
  'title': t.title,
  'due': t.due?.toIso8601String(),
  'reminder': t.reminder,
  'done': t.done,
  'conversationId': t.conversationId,
  'sourceAtMs': t.sourceAt?.inMilliseconds,
};

TaskItem taskFromJson(Map<String, dynamic> j) => TaskItem(
  id: j['id'] as String,
  title: j['title'] as String,
  due: _date(j['due']),
  reminder: j['reminder'] as bool? ?? false,
  done: j['done'] as bool? ?? false,
  conversationId: j['conversationId'] as String?,
  sourceAt: j['sourceAtMs'] == null ? null : _dur(j['sourceAtMs']),
);

Map<String, dynamic> conversationToJson(Conversation c) => {
  'id': c.id,
  'title': c.title,
  'mode': c.mode.name,
  'startedAt': c.startedAt.toIso8601String(),
  'lengthMs': c.length.inMilliseconds,
  'language': c.language,
  'peopleIds': c.peopleIds,
  'keyPoints': c.keyPoints,
  'decisions': c.decisions,
  'transcript': [
    for (final l in c.transcript)
      {'speakerId': l.speakerId, 'atMs': l.at.inMilliseconds, 'text': l.text, 'low': l.lowConfidenceWord},
  ],
  'moments': [
    for (final m in c.moments) {'atMs': m.at.inMilliseconds, 'label': m.label},
  ],
  'audioPaths': c.audioPaths,
  'stage': c.stage.name,
  'progress': c.transcribeProgress,
  'error': c.error,
  'uploaded': c.uploaded,
  'titleAuto': c.titleAuto,
  'mic': c.mic,
  'spokenLanguage': c.spokenLanguage,
  'peopleNames': c.peopleNames,
};

Conversation conversationFromJson(Map<String, dynamic> j) {
  final stage = _enum(ProcessingStage.values, j['stage'], ProcessingStage.ready);
  return Conversation(
    id: j['id'] as String,
    title: j['title'] as String,
    mode: _enum(Mode.values, j['mode'], Mode.general),
    startedAt: _date(j['startedAt']) ?? DateTime.now(),
    length: _dur(j['lengthMs']),
    language: j['language'] as String? ?? 'Auto-detect',
    peopleIds: _strings(j['peopleIds']),
    keyPoints: _strings(j['keyPoints']),
    decisions: _strings(j['decisions']),
    transcript: [
      for (final l in (j['transcript'] as List? ?? const []).cast<Map<String, dynamic>>())
        TranscriptLine(
          speakerId: l['speakerId'] as String,
          at: _dur(l['atMs']),
          text: l['text'] as String,
          lowConfidenceWord: l['low'] as String?,
        ),
    ],
    moments: [
      for (final m in (j['moments'] as List? ?? const []).cast<Map<String, dynamic>>())
        Moment(at: _dur(m['atMs']), label: m['label'] as String),
    ],
    audioPaths: _strings(j['audioPaths']),
    stage: stage,
    transcribeProgress: (j['progress'] as num?)?.toDouble() ?? (stage == ProcessingStage.ready ? 1 : 0),
    error: j['error'] as String?,
    uploaded: j['uploaded'] as bool? ?? true,
    titleAuto: j['titleAuto'] as bool? ?? false,
    mic: j['mic'] as String? ?? '',
    spokenLanguage: j['spokenLanguage'] as String? ?? '',
    peopleNames: _strings(j['peopleNames']),
  );
}

Map<String, dynamic>? accountToJson(Account? a) => a == null
    ? null
    : {
        'phone': a.phone,
        'name': a.name,
        'defaultMode': a.defaultMode.name,
        'consentAt': a.consentAt?.toIso8601String(),
        'plan': a.plan,
        'canSwitchPlan': a.canSwitchPlanForTesting,
      };

Account? accountFromJson(Object? o) {
  if (o is! Map<String, dynamic>) return null;
  return Account(
    phone: o['phone'] as String,
    name: o['name'] as String,
    defaultMode: _enum(Mode.values, o['defaultMode'], Mode.general),
    consentAt: _date(o['consentAt']),
    plan: o['plan'] as String? ?? 'free',
    canSwitchPlanForTesting: o['canSwitchPlan'] as bool? ?? false,
  );
}

// ---------- Server (API) shapes → models ----------

DateTime _fromSecs(Object? s) => DateTime.fromMillisecondsSinceEpoch(((s as num?) ?? 0).toDouble() * 1000 ~/ 1);
Duration _secs(Object? s) => Duration(milliseconds: (((s as num?) ?? 0).toDouble() * 1000).round());

ProcessingStage stageFromServer(String s) => switch (s) {
  'queued' || 'cleaning' => ProcessingStage.cleaning,
  'transcribing' => ProcessingStage.transcribing,
  'summarising' => ProcessingStage.summarising,
  'ready' => ProcessingStage.ready,
  _ => ProcessingStage.failed,
};

/// People ids for a conversation's speakers: `conversationId~S1`.
String speakerPersonId(String conversationId, String speaker) => '$conversationId~$speaker';

Account accountFromServer(Map<String, dynamic> u) => Account(
  phone: u['phone'] as String,
  name: u['name'] as String? ?? '',
  defaultMode: _enum(Mode.values, u['default_mode'], Mode.general),
  consentAt: u['consent_at'] == null ? null : _fromSecs(u['consent_at']),
  plan: u['plan'] as String? ?? 'free',
  canSwitchPlanForTesting: u['dev_plan_switch'] as bool? ?? false,
);

/// Returns the conversation and its speakers as people.
(Conversation, List<Person>) conversationFromServer(Map<String, dynamic> j, {required String myName}) {
  final id = j['id'] as String;
  final speakers = (j['speakers'] as List? ?? const []).cast<Map<String, dynamic>>();
  final people = <Person>[];
  for (final (i, s) in speakers.indexed) {
    final isMe = s['is_user'] as bool? ?? false;
    final name = (s['name'] as String? ?? '').trim();
    people.add(
      Person(
        id: speakerPersonId(id, s['id'] as String),
        name: name.isNotEmpty ? name : (isMe && myName.isNotEmpty ? myName : 'Speaker ${i + 1}'),
        isMe: isMe,
        colorIndex: i,
      ),
    );
  }
  final c = Conversation(
    id: id,
    title: j['title'] as String,
    mode: _enum(Mode.values, j['mode'], Mode.general),
    startedAt: _fromSecs(j['started_at']),
    length: Duration(seconds: (j['length_sec'] as num).toInt()),
    language: (j['language'] as String?)?.isNotEmpty == true ? j['language'] as String : 'Detecting…',
    peopleIds: [for (final p in people) p.id],
    peopleNames: _strings(j['people']),
    keyPoints: _strings(j['key_points']),
    decisions: _strings(j['decisions']),
    transcript: [
      for (final l in (j['transcript'] as List? ?? const []).cast<Map<String, dynamic>>())
        TranscriptLine(
          speakerId: speakerPersonId(id, l['speaker'] as String),
          at: _secs(l['at']),
          text: l['text'] as String,
          lowConfidenceWord: l['low_confidence_word'] as String?,
        ),
    ],
    moments: [
      for (final m in (j['moments'] as List? ?? const []).cast<Map<String, dynamic>>())
        Moment(at: _secs(m['at']), label: m['label'] as String),
    ],
    stage: stageFromServer(j['status'] as String),
    transcribeProgress: (j['progress'] as num?)?.toDouble() ?? 0,
    error: j['error'] as String?,
    mic: j['mic'] as String? ?? '',
  );
  return (c, people);
}

TaskItem taskFromServer(Map<String, dynamic> t) => TaskItem(
  id: t['id'] as String,
  title: t['title'] as String,
  due: t['due'] == null ? null : DateTime.tryParse(t['due'] as String),
  done: t['done'] as bool? ?? false,
  conversationId: t['conversation_id'] as String?,
  sourceAt: t['source_at_sec'] == null ? null : _secs(t['source_at_sec']),
);
