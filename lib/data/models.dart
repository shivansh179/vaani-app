import 'package:flutter/material.dart';

import '../app/theme.dart';

enum Mode { sales, doctor, student, business, general }

extension ModeLabel on Mode {
  String get label => switch (this) {
    Mode.sales => 'Sales',
    Mode.doctor => 'Doctor',
    Mode.student => 'Student',
    Mode.business => 'Business',
    Mode.general => 'General',
  };
  IconData get icon => switch (this) {
    Mode.sales => Icons.work_outline,
    Mode.doctor => Icons.medical_services_outlined,
    Mode.student => Icons.school_outlined,
    Mode.business => Icons.storefront_outlined,
    Mode.general => Icons.chat_bubble_outline,
  };
}

class Person {
  final String id;
  String name;
  final String? org;
  final bool isMe;
  final int colorIndex;

  Person({required this.id, required this.name, this.org, this.isMe = false, this.colorIndex = 0});

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  /// "Rahul Mehta" → "Rahul"; unnamed speakers keep their number ("Speaker 2").
  String get firstName => RegExp(r'^Speaker \d+$').hasMatch(name) ? name : name.split(' ').first;

  Color get color => isMe ? VColors.speakerYou : VColors.speakers[colorIndex % VColors.speakers.length];
}

class TranscriptLine {
  final String speakerId;
  final Duration at;
  String text;

  /// A word the speech model was unsure about (shown with a dotted underline).
  String? lowConfidenceWord;

  TranscriptLine({required this.speakerId, required this.at, required this.text, this.lowConfidenceWord});
}

class Moment {
  final Duration at;
  String label;
  Moment({required this.at, required this.label});
}

class TaskItem {
  final String id;
  String title;
  DateTime? due;
  bool reminder;
  bool done;
  final String? conversationId;

  /// Where in the conversation this task was heard (links to the transcript).
  final Duration? sourceAt;

  TaskItem({
    required this.id,
    required this.title,
    this.due,
    this.reminder = false,
    this.done = false,
    this.conversationId,
    this.sourceAt,
  });
}

/// uploading → (server) cleaning → transcribing → summarising → ready; failed at any step.
enum ProcessingStage { uploading, cleaning, transcribing, summarising, ready, failed }

class Conversation {
  final String id;
  String title;
  Mode mode;
  final DateTime startedAt;
  final Duration length;
  String language;
  List<String> peopleIds;
  List<String> keyPoints;
  List<String> decisions;
  List<TranscriptLine> transcript;
  List<Moment> moments;
  List<String> audioPaths;

  ProcessingStage stage;
  double transcribeProgress;

  /// Why processing failed, in words the user can act on.
  String? error;

  /// False until the audio has reached the server (a failed upload is retried from the phone).
  bool uploaded;

  /// Title chosen by the app (the AI may replace it with a better one).
  bool titleAuto;
  String mic;

  /// Language picked on the recording screen: '' (auto), 'en' or 'hi'.
  String spokenLanguage;

  /// Names the user said were present (sent to the AI to help name speakers).
  List<String> peopleNames;

  Conversation({
    required this.id,
    required this.title,
    required this.mode,
    required this.startedAt,
    required this.length,
    this.language = 'Hinglish',
    List<String>? peopleIds,
    List<String>? keyPoints,
    List<String>? decisions,
    List<TranscriptLine>? transcript,
    List<Moment>? moments,
    List<String>? audioPaths,
    this.stage = ProcessingStage.ready,
    this.transcribeProgress = 1,
    this.error,
    this.uploaded = true,
    this.titleAuto = false,
    this.mic = '',
    this.spokenLanguage = '',
    List<String>? peopleNames,
  }) : peopleNames = peopleNames ?? [],
       peopleIds = peopleIds ?? [],
       keyPoints = keyPoints ?? [],
       decisions = decisions ?? [],
       transcript = transcript ?? [],
       moments = moments ?? [],
       audioPaths = audioPaths ?? [];

  bool get isReady => stage == ProcessingStage.ready;
  bool get isProcessing => stage != ProcessingStage.ready && stage != ProcessingStage.failed;
}

/// The signed-in user.
class Account {
  final String phone; // 10-digit Indian mobile, without +91
  String name;
  Mode defaultMode;
  DateTime? consentAt;
  String plan; // 'free' | 'pro'

  /// The test server lets you switch plans without paying.
  bool canSwitchPlanForTesting;

  Account({
    required this.phone,
    required this.name,
    this.defaultMode = Mode.general,
    this.consentAt,
    this.plan = 'free',
    this.canSwitchPlanForTesting = false,
  });

  bool get isComplete => name.trim().isNotEmpty && consentAt != null;

  String get displayPhone => '+91 ${phone.substring(0, 5)} ${phone.substring(5)}';
}
