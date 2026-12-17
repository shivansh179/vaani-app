import 'package:flutter/material.dart';

import '../app/format.dart';
import '../app/theme.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../data/plan.dart';

class VCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  const VCard({super.key, required this.child, this.padding = const EdgeInsets.all(VSpace.lg), this.onTap});

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  final String title;
  final String? action;
  final VoidCallback? onAction;
  const SectionHeader(this.title, {super.key, this.action, this.onAction});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: VSpace.xl, bottom: VSpace.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(child: Text(title, style: VText.headline)),
          if (action != null) TextButton(onPressed: onAction, child: Text(action!)),
        ],
      ),
    );
  }
}

/// Small rounded label, e.g. the conversation mode "Sales".
class TagChip extends StatelessWidget {
  final String label;
  final bool strong;
  const TagChip(this.label, {super.key, this.strong = true});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: strong ? VColors.primaryContainer : VColors.n2,
        borderRadius: BorderRadius.circular(VRadius.chip),
      ),
      child: Text(label, style: VText.label.copyWith(color: strong ? VColors.primary : VColors.n7)),
    );
  }
}

class AiBadge extends StatelessWidget {
  final String label;
  const AiBadge({super.key, this.label = 'AI-generated'});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: VColors.primaryContainer, borderRadius: BorderRadius.circular(VRadius.pill)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.auto_awesome, size: 14, color: VColors.primary),
          const SizedBox(width: 4),
          Text(label, style: VText.label.copyWith(color: VColors.primary, fontSize: 13)),
        ],
      ),
    );
  }
}

class PersonAvatar extends StatelessWidget {
  final Person person;
  final double size;
  const PersonAvatar(this.person, {super.key, this.size = 36});

  @override
  Widget build(BuildContext context) {
    final bg = person.isMe ? VColors.primaryContainer : person.color;
    final fg = person.isMe ? VColors.primary : VColors.onPrimary;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        shape: BoxShape.circle,
        border: Border.all(color: VColors.n0, width: 2),
      ),
      child: Text(
        person.initials,
        style: TextStyle(color: fg, fontWeight: FontWeight.w600, fontSize: size * 0.36, height: 1),
      ),
    );
  }
}

/// Overlapping avatars with a white ring so initials never clip.
class AvatarStack extends StatelessWidget {
  final List<Person> people;
  final double size;
  const AvatarStack(this.people, {super.key, this.size = 32});

  @override
  Widget build(BuildContext context) {
    final shown = people.take(3).toList();
    return SizedBox(
      width: size + (shown.length - 1) * size * 0.65,
      height: size,
      child: Stack(
        children: [
          for (var i = 0; i < shown.length; i++)
            Positioned(
              left: i * size * 0.65,
              child: PersonAvatar(shown[i], size: size),
            ),
        ],
      ),
    );
  }
}

/// Due date chip: amber when due today, red-ish when overdue, grey otherwise.
class DueChip extends StatelessWidget {
  final DateTime due;
  const DueChip(this.due, {super.key});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final overdue = due.isBefore(now);
    final today = isSameDay(due, now);
    final bg = overdue
        ? const Color(0xFFFEE4E2)
        : today
        ? VColors.accentContainer
        : VColors.n2;
    final fg = overdue
        ? VColors.error
        : today
        ? VColors.accentText
        : VColors.n7;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(VRadius.chip)),
      child: Text(
        overdue && !today ? 'Overdue · ${formatDue(due)}' : formatDue(due),
        style: VText.label.copyWith(color: fg, fontSize: 13),
      ),
    );
  }
}

/// One task row — the same round checkbox everywhere (the designs mixed round and square).
class TaskRow extends StatelessWidget {
  final TaskItem task;
  final VoidCallback onToggle;
  final VoidCallback? onSourceTap;
  final bool showSource;
  final String? subtitle;
  const TaskRow({
    super.key,
    required this.task,
    required this.onToggle,
    this.onSourceTap,
    this.showSource = false,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          checked: task.done,
          label: task.done ? 'Mark not done' : 'Mark done',
          child: IconButton(
            onPressed: onToggle,
            padding: EdgeInsets.zero,
            visualDensity: VisualDensity.compact,
            icon: Icon(
              task.done ? Icons.check_circle : Icons.radio_button_unchecked,
              color: task.done ? VColors.success : VColors.n6,
              size: 26,
            ),
          ),
        ),
        const SizedBox(width: VSpace.sm),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 9),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  task.title,
                  style: VText.body.copyWith(
                    decoration: task.done ? TextDecoration.lineThrough : null,
                    color: task.done ? VColors.n6 : VColors.n9,
                  ),
                ),
                if (subtitle != null) Text(subtitle!, style: VText.caption),
                if (!task.done && (task.due != null || (showSource && task.sourceAt != null)))
                  Padding(
                    padding: const EdgeInsets.only(top: VSpace.sm),
                    child: Wrap(
                      spacing: VSpace.sm,
                      runSpacing: VSpace.sm,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (task.due != null) DueChip(task.due!),
                        if (task.reminder) const Icon(Icons.notifications_none, size: 20, color: VColors.n7),
                        if (showSource && task.sourceAt != null)
                          ActionChip(
                            onPressed: onSourceTap,
                            label: Text('From ${formatTimecode(task.sourceAt!)}'),
                            labelStyle: VText.label.copyWith(color: VColors.primary, fontSize: 13),
                            backgroundColor: VColors.primaryContainer,
                            side: BorderSide.none,
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            visualDensity: VisualDensity.compact,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(VRadius.chip)),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class Bullet extends StatelessWidget {
  final String text;
  final Color color;
  const Bullet(this.text, {super.key, this.color = VColors.primary});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 9, right: 12),
            child: Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
          ),
          Expanded(child: Text(text, style: VText.body)),
        ],
      ),
    );
  }
}

/// Upgrade sheet shown for any feature the current plan doesn't include.
Future<void> showUpgradeSheet(BuildContext context, PlanFeature feature) {
  final state = AppScope.read(context);
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(VSpace.xl, 0, VSpace.xl, VSpace.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.lock_outline, color: VColors.primary, size: 32),
              const SizedBox(height: VSpace.md),
              Text('${feature.label} is on Pro', style: VText.title),
              const SizedBox(height: VSpace.sm),
              Text('You\'re on the ${state.plan.name} plan. Pro adds:', style: VText.body.copyWith(color: VColors.n7)),
              const SizedBox(height: VSpace.sm),
              Bullet('${formatHours(Plan.pro.monthlyHours)} hrs of recording each month'),
              for (final f in Plan.pro.features) Bullet(f.label),
              const SizedBox(height: VSpace.lg),
              FilledButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Payments arrive in a later build')));
                },
                child: Text('Upgrade · ${Plan.pro.priceLabel}'),
              ),
              Center(
                child: TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Not now')),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

void showComingSoon(BuildContext context, String what) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$what arrives in a later build')));
}
