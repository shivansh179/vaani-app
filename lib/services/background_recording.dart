import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Keeps recording alive when the app is in the background.
/// Android: starts a microphone foreground service with an ongoing notification
/// (timer included). iOS: handled by the `audio` background mode in Info.plist.
class BackgroundRecording {
  BackgroundRecording._();
  static const _channel = MethodChannel('vaani/recording');

  static bool get _supported => !kIsWeb && Platform.isAndroid;

  static Future<void> requestNotificationPermission() async {
    if (!_supported) return;
    try {
      await _channel.invokeMethod('requestNotifications');
    } catch (_) {}
  }

  /// Starts or refreshes the "Recording" notification.
  static Future<void> update({required String title, required Duration elapsed, required bool paused}) async {
    if (!_supported) return;
    try {
      await _channel.invokeMethod('update', {'title': title, 'elapsedMs': elapsed.inMilliseconds, 'paused': paused});
    } catch (e) {
      debugPrint('Background recording unavailable: $e');
    }
  }

  static Future<void> stop() async {
    if (!_supported) return;
    try {
      await _channel.invokeMethod('stop');
    } catch (_) {}
  }
}
