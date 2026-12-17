import 'models.dart';

/// JSON (de)serialisation for on-device storage. Keep in sync with models.dart.
const schemaVersion = 1;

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
  'isDemo': c.isDemo,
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
    transcribeProgress: stage == ProcessingStage.ready ? 1 : 0,
    isDemo: j['isDemo'] as bool? ?? false,
  );
}

Map<String, dynamic>? accountToJson(Account? a) => a == null
    ? null
    : {'phone': a.phone, 'name': a.name, 'defaultMode': a.defaultMode.name, 'consentAt': a.consentAt?.toIso8601String()};

Account? accountFromJson(Object? o) {
  if (o is! Map<String, dynamic>) return null;
  return Account(
    phone: o['phone'] as String,
    name: o['name'] as String,
    defaultMode: _enum(Mode.values, o['defaultMode'], Mode.general),
    consentAt: _date(o['consentAt']),
  );
}
