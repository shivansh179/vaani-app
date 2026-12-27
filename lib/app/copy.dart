import 'package:flutter/material.dart';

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
  static const audioPromise =
      'Audio is deleted from our server once it\'s transcribed, and from this phone after $audioRetentionDays days';

  static const recordingNotice =
      'Hi, I\'m recording this conversation with $appName to take notes. '
      'The audio is only used to make a transcript and is then deleted.';

  /// Keep in sync with the server (backend/app/pipeline.py deletes audio after transcription).
  static const processingPromise =
      'Audio is sent to Vaani\'s server and our speech-to-text partner, Sarvam AI, to make the transcript. '
      'We delete it from our server after that. '
      'Your notes are saved in your account.';

  static const privacyPoints = <(IconData, String, String)>[
    (Icons.auto_delete_outlined, 'Audio deletes itself', '$audioPromise. Transcripts and summaries stay until you delete them.'),
    (Icons.lock_outline, 'Private processing', processingPromise),
    (
      Icons.record_voice_over_outlined,
      'Tell people before you record',
      'Many places require consent. $appName gives you a notice to share.',
    ),
    (Icons.delete_sweep_outlined, 'Your data, your control', 'Delete any conversation, or everything, from Profile.'),
  ];
}
