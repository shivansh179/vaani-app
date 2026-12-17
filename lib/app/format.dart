/// Indian-English date/time formatting without extra packages.
/// Weekdays are always computed from real dates (the designs had wrong ones).
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

String formatTime(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final m = d.minute.toString().padLeft(2, '0');
  return '$h:$m ${d.hour < 12 ? 'am' : 'pm'}';
}

/// "Today", "Yesterday", "Tomorrow", or "Mon, 15 Dec".
String formatDay(DateTime d, {DateTime? now}) {
  final today = _dateOnly(now ?? DateTime.now());
  final diff = _dateOnly(d).difference(today).inDays;
  if (diff == 0) return 'Today';
  if (diff == -1) return 'Yesterday';
  if (diff == 1) return 'Tomorrow';
  return '${_days[d.weekday - 1]}, ${d.day} ${_months[d.month - 1]}';
}

String formatHeaderDate(DateTime d) => '${_days[d.weekday - 1]}, ${d.day} ${_months[d.month - 1]}';

String formatDue(DateTime d) {
  final hasTime = !(d.hour == 0 && d.minute == 0);
  return hasTime ? '${formatDay(d)}, ${formatTime(d)}' : formatDay(d);
}

String formatMinutes(Duration d) {
  final m = d.inMinutes;
  if (m < 1) return '${d.inSeconds} sec';
  if (m < 60) return '$m min';
  final h = m ~/ 60, r = m % 60;
  return r == 0 ? '$h hr' : '$h hr $r min';
}

/// Elapsed timecode "03:12" or "1:03:12".
String formatTimecode(Duration d) {
  final h = d.inHours, m = d.inMinutes % 60, s = d.inSeconds % 60;
  final mm = m.toString().padLeft(2, '0'), ss = s.toString().padLeft(2, '0');
  return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
}

String formatHours(double h) {
  final s = h.toStringAsFixed(1);
  return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
}

String monthStart(DateTime d) => '1 ${_months[d.month - 1]}';

bool isSameDay(DateTime a, DateTime b) => _dateOnly(a) == _dateOnly(b);

String greeting(DateTime now) {
  if (now.hour < 12) return 'Good morning';
  if (now.hour < 17) return 'Good afternoon';
  return 'Good evening';
}
