import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../data/app_state.dart';
import '../data/plan.dart';
import '../widgets/common.dart';

/// Ask is a Pro feature (see plan.dart). Full chat comes in a later round.
class AskScreen extends StatelessWidget {
  const AskScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final unlocked = state.plan.has(PlanFeature.askMemory);
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.all(VSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Ask', style: VText.title),
            const SizedBox(height: VSpace.xs),
            Text('Ask anything about your past conversations', style: VText.body.copyWith(color: VColors.n7)),
            const SizedBox(height: VSpace.xl),
            for (final q in const [
              'What price did Rahul agree to?',
              'When is my next call with Acme?',
              'What did Neha need today?',
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: VSpace.sm),
                child: VCard(
                  onTap: () => unlocked ? showComingSoon(context, 'Ask') : showUpgradeSheet(context, PlanFeature.askMemory),
                  child: Row(
                    children: [
                      const Icon(Icons.auto_awesome, color: VColors.primary, size: 20),
                      const SizedBox(width: VSpace.md),
                      Expanded(child: Text(q, style: VText.body)),
                      if (!unlocked) const Icon(Icons.lock_outline, size: 18, color: VColors.n6),
                    ],
                  ),
                ),
              ),
            const Spacer(),
            if (!unlocked)
              FilledButton.icon(
                onPressed: () => showUpgradeSheet(context, PlanFeature.askMemory),
                icon: const Icon(Icons.lock_open),
                label: const Text('Unlock Ask with Pro'),
              ),
          ],
        ),
      ),
    );
  }
}
