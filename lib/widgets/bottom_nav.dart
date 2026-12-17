import 'package:flutter/material.dart';

import '../app/theme.dart';

/// The one bottom nav used everywhere: Home · Memory · Record · Ask · Tasks.
/// (The designs had 4- and 5-tab variants and a missing Record button on some screens.)
class VBottomNav extends StatelessWidget {
  final int index; // 0 Home, 1 Memory, 2 Ask, 3 Tasks
  final ValueChanged<int> onTap;
  final VoidCallback onRecord;
  final int tasksBadge;

  const VBottomNav({super.key, required this.index, required this.onTap, required this.onRecord, this.tasksBadge = 0});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: VColors.n0,
        border: Border(top: BorderSide(color: VColors.n3)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 84,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _item(0, Icons.home_outlined, Icons.home, 'Home'),
              _item(1, Icons.psychology_outlined, Icons.psychology, 'Memory'),
              Expanded(child: _RecordButton(onTap: onRecord)),
              _item(2, Icons.auto_awesome_outlined, Icons.auto_awesome, 'Ask'),
              _item(3, Icons.task_alt_outlined, Icons.task_alt, 'Tasks', badge: tasksBadge),
            ],
          ),
        ),
      ),
    );
  }

  Widget _item(int i, IconData icon, IconData activeIcon, String label, {int badge = 0}) {
    final active = index == i;
    return Expanded(
      child: Semantics(
        selected: active,
        button: true,
        label: label,
        child: InkWell(
          onTap: () => onTap(i),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Container(
                  width: 60,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: active ? VColors.primaryContainer : Colors.transparent,
                    borderRadius: BorderRadius.circular(VRadius.pill),
                  ),
                  child: Badge(
                    isLabelVisible: badge > 0,
                    label: Text('$badge'),
                    backgroundColor: VColors.primary,
                    child: Icon(active ? activeIcon : icon, color: active ? VColors.primary : VColors.n7),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  label,
                  style: VText.caption.copyWith(
                    color: active ? VColors.primary : VColors.n7,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RecordButton extends StatelessWidget {
  final VoidCallback onTap;
  const _RecordButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Record a conversation',
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: VColors.primary,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(color: VColors.primary.withValues(alpha: 0.3), blurRadius: 12, offset: const Offset(0, 4)),
                  ],
                ),
                child: const Icon(Icons.mic, color: VColors.onPrimary, size: 28),
              ),
              const SizedBox(height: 2),
              Text(
                'Record',
                style: VText.caption.copyWith(color: VColors.primary, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
