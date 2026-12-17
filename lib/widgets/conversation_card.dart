import 'package:flutter/material.dart';

import '../app/format.dart';
import '../app/theme.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../screens/conversation_screen.dart';
import '../screens/processing_screen.dart';
import 'common.dart';

class ConversationCard extends StatelessWidget {
  final Conversation conversation;
  const ConversationCard(this.conversation, {super.key});

  static void open(BuildContext context, Conversation c) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => c.isReady || (c.stage == ProcessingStage.failed && c.transcript.isNotEmpty)
            ? ConversationScreen(conversationId: c.id)
            : ProcessingScreen(conversationId: c.id),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final c = conversation;
    final others = c.peopleIds.map(state.person).where((p) => !p.isMe).toList();
    return VCard(
      onTap: () => open(context, c),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              TagChip(c.mode.label, strong: c.mode != Mode.general),
              const Spacer(),
              if (others.isNotEmpty) AvatarStack(others),
            ],
          ),
          const SizedBox(height: VSpace.md),
          Text(
            c.title,
            style: VText.headline.copyWith(fontWeight: FontWeight.w500),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: VSpace.xs),
          if (c.isReady)
            Text(
              '${formatDay(c.startedAt)} · ${formatTime(c.startedAt)} · ${formatMinutes(c.length)}',
              style: VText.label.copyWith(color: VColors.n7, fontWeight: FontWeight.w400),
            )
          else if (c.stage == ProcessingStage.failed)
            Text(
              !c.uploaded
                  ? 'Not uploaded yet · tap to retry'
                  : c.transcript.isNotEmpty
                  ? 'Transcript ready · summary failed'
                  : 'Processing failed · tap to retry',
              style: VText.label.copyWith(color: VColors.error),
            )
          else ...[
            Text(switch (c.stage) {
              ProcessingStage.uploading => 'Uploading…',
              ProcessingStage.cleaning => 'Preparing audio…',
              ProcessingStage.summarising => 'Writing summary…',
              _ => 'Transcribing… ${(c.transcribeProgress * 100).round()}%',
            }, style: VText.label.copyWith(color: VColors.primary)),
            const SizedBox(height: VSpace.sm),
            ClipRRect(
              borderRadius: BorderRadius.circular(VRadius.pill),
              child: LinearProgressIndicator(
                value: c.stage == ProcessingStage.transcribing ? c.transcribeProgress : null,
                minHeight: 6,
                backgroundColor: VColors.primaryContainer,
                color: VColors.primary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
