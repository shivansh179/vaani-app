import 'package:flutter/material.dart';

import '../app/format.dart';
import '../app/theme.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../widgets/common.dart';
import 'conversation_screen.dart';

class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key});

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  bool _showDone = false;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final now = DateTime.now();
    final open = state.openTasks;
    final today = open.where((t) => t.due != null && (isSameDay(t.due!, now) || t.due!.isBefore(now))).toList();
    final upcoming = open.where((t) => t.due != null && !today.contains(t)).toList();
    final someday = open.where((t) => t.due == null).toList();
    final done = state.doneTasks;

    Widget group(String title, List<TaskItem> tasks) {
      if (tasks.isEmpty) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: VSpace.xl, bottom: VSpace.sm),
            child: Text('$title · ${tasks.length}', style: VText.label.copyWith(color: VColors.n7)),
          ),
          VCard(
            padding: const EdgeInsets.fromLTRB(VSpace.sm, VSpace.xs, VSpace.lg, VSpace.xs),
            child: Column(
              children: [
                for (var i = 0; i < tasks.length; i++) ...[
                  if (i > 0) const Padding(padding: EdgeInsets.only(left: 48), child: Divider()),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: VSpace.sm),
                    child: TaskRow(
                      task: tasks[i],
                      onToggle: () => state.toggleTask(tasks[i]),
                      subtitle: tasks[i].conversationId == null ? null : state.conversation(tasks[i].conversationId!)?.title,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      );
    }

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(VSpace.lg, VSpace.lg, VSpace.lg, VSpace.xxl),
        children: [
          Row(
            children: [
              const Expanded(child: Text('Tasks', style: VText.title)),
              IconButton.filledTonal(
                tooltip: 'Add task',
                onPressed: () => addTaskDialog(context, state, null),
                icon: const Icon(Icons.add),
              ),
            ],
          ),
          if (open.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: VSpace.xxl),
              child: Column(
                children: [
                  const Icon(Icons.task_alt, size: 56, color: VColors.success),
                  const SizedBox(height: VSpace.md),
                  const Text('All caught up', style: VText.headline),
                  const SizedBox(height: VSpace.xs),
                  Text(
                    'Tasks from your conversations will show up here.',
                    style: VText.body.copyWith(color: VColors.n7),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          group('Today', today),
          group('Upcoming', upcoming),
          group('No date', someday),
          if (done.isNotEmpty) ...[
            const SizedBox(height: VSpace.md),
            TextButton(
              onPressed: () => setState(() => _showDone = !_showDone),
              child: Text(_showDone ? 'Hide done (${done.length})' : 'Show done (${done.length})'),
            ),
            if (_showDone) group('Done', done),
          ],
        ],
      ),
    );
  }
}
