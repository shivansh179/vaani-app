import 'package:vaani/data/app_state.dart';
import 'package:vaani/data/models.dart';

import 'sample_data.dart';

/// Signed-in test user with the sample story loaded (no server).
AppState seededState({DateTime? now}) {
  final s = AppState.test(
    account: Account(phone: '9876543210', name: 'Arjun Shah', consentAt: DateTime.now()),
  );
  final d = SampleData.build(now ?? _midday());
  s.debugSeed(people: d.people, conversations: d.conversations, tasks: d.tasks);
  return s;
}

/// Signed-in test user with nothing recorded yet.
AppState emptyState() => AppState.test(
  account: Account(phone: '9876543210', name: 'Arjun Shah', consentAt: DateTime.now()),
);

/// Sample data is built around "now"; right after midnight it would spill into yesterday,
/// so tests anchor it at midday today.
DateTime _midday() {
  final n = DateTime.now();
  return n.hour >= 12 ? n : DateTime(n.year, n.month, n.day, 12);
}
