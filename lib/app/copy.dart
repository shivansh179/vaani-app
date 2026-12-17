/// Single source of truth for product name and promises.
/// The Stitch review found these worded differently (and contradicting
/// each other) across screens — change them here only.
class Copy {
  Copy._();

  static const appName = 'Vaani';

  /// PRODUCT DECISION (placeholder until confirmed): the designs said
  /// "Audio is deleted after processing" but also offer reprocessing.
  /// Keeping audio on-device for a short window makes both true.
  static const audioRetentionDays = 7;
  static const audioPromise = 'Audio stays on this phone for $audioRetentionDays days, then it\'s deleted';

  static const recordingNotice =
      'Hi, I\'m recording this conversation with $appName to take notes. '
      'Audio stays on my phone and is deleted after $audioRetentionDays days.';

  static const demoNotice = 'Demo summary — connect the AI backend to get real transcripts and summaries.';
}
