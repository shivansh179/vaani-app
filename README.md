# Vaani — Flutter app

Built from the Stitch project "Product Design v1" (core loop, round 1).

## Run
```bash
cd ~/vaani
flutter run                 # on a connected phone or the Pixel_9 emulator
flutter build apk --debug   # Gradle build → build/app/outputs/flutter-apk/app-debug.apk
flutter test
```

## What's in round 1
- Home (B1 + new-user empty state), one bottom nav everywhere
- Recording (B3): real mic recording (`record` package, .m4a on device), live waveform,
  pause/resume, mark moments, mic picker (B2), recording-notice, Stop → Save sheet (B9), Discard
- Processing (B11) → Conversation: Summary / Transcript / Tasks (C1–C3)
- Memory (search), Tasks (Today / Upcoming / Done), Ask (Pro-locked)

## Single sources of truth (fixes from the design review)
- `lib/app/theme.dart` — DS1 tokens (colours, type, radii). No hard-coded styles elsewhere.
- `lib/app/copy.dart` — app name + audio/privacy promise.
- `lib/data/plan.dart` — what Free vs Pro get.
- `lib/data/sample_data.dart` — one consistent demo story (user Arjun Shah ≠ client Rahul Mehta).

## Not real yet
- AI transcription/summary is simulated in `AppState._runPipeline` — replace with the backend.
- Data is in memory only (lost on restart). No login, payments, WhatsApp, calendar.
- Recording stops if the app is backgrounded (needs an Android foreground service).
