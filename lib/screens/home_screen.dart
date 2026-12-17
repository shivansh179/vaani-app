import 'package:flutter/material.dart';

import '../app/format.dart';
import '../app/theme.dart';
import '../data/app_state.dart';
import '../widgets/common.dart';
import '../widgets/conversation_card.dart';
import 'profile_screen.dart';

class HomeScreen extends StatelessWidget {
  final VoidCallback onSeeAllTasks;
  final VoidCallback onSeeAllConversations;
  final VoidCallback onSearch;

  const HomeScreen({super.key, required this.onSeeAllTasks, required this.onSeeAllConversations, required this.onSearch});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final now = DateTime.now();
    final convs = state.conversations;
    final todayPoints = convs
        .where((c) => c.isReady && !c.isDemo && isSameDay(c.startedAt, now) && c.keyPoints.isNotEmpty)
        .map((c) => c.keyPoints.first)
        .take(3)
        .toList();
    final tasks = state.openTasks.take(2).toList();

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(VSpace.lg, VSpace.lg, VSpace.lg, VSpace.xxl),
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${greeting(now)}, ${state.me.firstName}', style: VText.title.copyWith(fontSize: 26)),
                    Text(
                      formatHeaderDate(now),
                      style: VText.label.copyWith(color: VColors.n7, fontWeight: FontWeight.w400),
                    ),
                  ],
                ),
              ),
              IconButton(onPressed: onSearch, tooltip: 'Search', icon: const Icon(Icons.search, size: 28)),
              const SizedBox(width: VSpace.xs),
              Semantics(
                button: true,
                label: 'Profile',
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ProfileScreen())),
                  child: PersonAvatar(state.me, size: 44),
                ),
              ),
            ],
          ),
          const SizedBox(height: VSpace.lg),
          _UsageCard(),
          if (convs.isEmpty) ...[const SizedBox(height: VSpace.xl), const _EmptyState()],
          if (todayPoints.isNotEmpty) ...[
            const SectionHeader('Today'),
            VCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const AiBadge(),
                  const SizedBox(height: VSpace.sm),
                  for (final p in todayPoints) Bullet(p),
                ],
              ),
            ),
          ],
          if (tasks.isNotEmpty) ...[
            SectionHeader('Tasks due', action: 'See all', onAction: onSeeAllTasks),
            for (final t in tasks)
              Padding(
                padding: const EdgeInsets.only(bottom: VSpace.sm),
                child: VCard(
                  padding: const EdgeInsets.fromLTRB(VSpace.sm, VSpace.sm, VSpace.lg, VSpace.md),
                  child: TaskRow(task: t, onToggle: () => state.toggleTask(t)),
                ),
              ),
          ],
          if (convs.isNotEmpty) ...[
            SectionHeader('Recent conversations', action: 'See all', onAction: onSeeAllConversations),
            for (final c in convs.take(3))
              Padding(
                padding: const EdgeInsets.only(bottom: VSpace.sm),
                child: ConversationCard(c),
              ),
          ],
        ],
      ),
    );
  }
}

class _UsageCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final low = state.hoursLeft < 0.5;
    return VCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(child: Text('Recording this month', style: VText.label)),
              TagChip('${state.plan.name} plan', strong: false),
            ],
          ),
          const SizedBox(height: VSpace.md),
          // Fills by hours USED (the designs mixed "used" and "left").
          ClipRRect(
            borderRadius: BorderRadius.circular(VRadius.pill),
            child: LinearProgressIndicator(
              value: state.usedFraction,
              minHeight: 8,
              backgroundColor: VColors.n2,
              color: low ? VColors.accent : VColors.primary,
            ),
          ),
          const SizedBox(height: VSpace.sm),
          Text(
            state.quotaLabel,
            style: VText.label.copyWith(color: VColors.n7, fontWeight: FontWeight.w400),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return VCard(
      padding: const EdgeInsets.all(VSpace.xl),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: const BoxDecoration(color: VColors.primaryContainer, shape: BoxShape.circle),
            child: const Icon(Icons.mic, color: VColors.primary, size: 32),
          ),
          const SizedBox(height: VSpace.lg),
          const Text('Record your first conversation', style: VText.headline, textAlign: TextAlign.center),
          const SizedBox(height: VSpace.sm),
          Text(
            'Tap Record below. Keep the phone between speakers — Hindi, English and Hinglish all work.',
            style: VText.body.copyWith(color: VColors.n7),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: VSpace.md),
          TextButton(
            onPressed: () => AppScope.read(context).loadSampleData(),
            child: const Text('Or explore with a sample conversation'),
          ),
        ],
      ),
    );
  }
}
