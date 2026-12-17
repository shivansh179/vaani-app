import 'package:flutter/material.dart';

import '../app/copy.dart';
import '../app/format.dart';
import '../app/theme.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../data/plan.dart';
import '../widgets/common.dart';
import 'conversation_screen.dart' show askText;

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  Future<bool> _confirm(BuildContext context, {required String title, required String body, required String action}) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: VColors.error),
            child: Text(action),
          ),
        ],
      ),
    );
    return ok == true;
  }

  void _privacySheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(VSpace.xl, 0, VSpace.xl, VSpace.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Privacy & data', style: VText.title),
              const SizedBox(height: VSpace.md),
              for (final (icon, title, body) in Copy.privacyPoints)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: VSpace.sm),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(icon, color: VColors.primary),
                      const SizedBox(width: VSpace.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title, style: VText.body.copyWith(fontWeight: FontWeight.w600)),
                            Text(
                              body,
                              style: VText.label.copyWith(color: VColors.n7, fontWeight: FontWeight.w400),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final account = state.account;
    if (account == null) return const Scaffold();

    return Scaffold(
      appBar: AppBar(title: const Text('Profile', style: VText.headline)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(VSpace.lg, 0, VSpace.lg, VSpace.xxl),
        children: [
          VCard(
            child: Row(
              children: [
                PersonAvatar(state.me, size: 52),
                const SizedBox(width: VSpace.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(account.name, style: VText.headline),
                      Text(
                        account.displayPhone,
                        style: VText.label.copyWith(color: VColors.n7, fontWeight: FontWeight.w400),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: () async {
                    final n = await askText(context, title: 'Your name', initial: account.name);
                    if (n != null) state.renameMe(n);
                  },
                  child: const Text('Edit'),
                ),
              ],
            ),
          ),
          const SizedBox(height: VSpace.md),
          VCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${state.plan.name} plan', style: VText.headline),
                const SizedBox(height: VSpace.md),
                ClipRRect(
                  borderRadius: BorderRadius.circular(VRadius.pill),
                  child: LinearProgressIndicator(value: state.usedFraction, minHeight: 8, backgroundColor: VColors.n2),
                ),
                const SizedBox(height: VSpace.sm),
                Text(
                  state.quotaLabel,
                  style: VText.label.copyWith(color: VColors.n7, fontWeight: FontWeight.w400),
                ),
                if (state.plan != Plan.pro) ...[
                  const SizedBox(height: VSpace.lg),
                  FilledButton(
                    onPressed: () => showUpgradeSheet(context, PlanFeature.askMemory),
                    child: Text('Upgrade to Pro · ${formatHours(Plan.pro.monthlyHours)} hrs/month'),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: VSpace.md),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.shield_outlined),
                  title: const Text('Privacy & data'),
                  subtitle: const Text('Audio deleted after ${Copy.audioRetentionDays} days'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _privacySheet(context),
                ),
                const Divider(indent: 56),
                ListTile(
                  leading: const Icon(Icons.tune),
                  title: const Text('Default mode'),
                  subtitle: Text(account.defaultMode.label),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    final m = await showModalBottomSheet<Mode>(
                      context: context,
                      builder: (ctx) => SafeArea(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final mode in Mode.values)
                              ListTile(
                                leading: Icon(mode.icon, color: VColors.primary),
                                title: Text(mode.label),
                                trailing: mode == account.defaultMode ? const Icon(Icons.check, color: VColors.primary) : null,
                                onTap: () => Navigator.pop(ctx, mode),
                              ),
                          ],
                        ),
                      ),
                    );
                    if (m != null) {
                      account.defaultMode = m;
                      state.touch();
                    }
                  },
                ),
                const Divider(indent: 56),
                ListTile(
                  leading: const Icon(Icons.science_outlined),
                  title: Text(state.hasSampleData ? 'Remove sample conversations' : 'Add sample conversations'),
                  subtitle: const Text('A demo client call to explore the app'),
                  onTap: () => state.hasSampleData ? state.removeSampleData() : state.loadSampleData(),
                ),
              ],
            ),
          ),
          const SizedBox(height: VSpace.md),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.delete_outline, color: VColors.error),
                  title: const Text('Delete all conversations', style: TextStyle(color: VColors.error)),
                  onTap: () async {
                    final ok = await _confirm(
                      context,
                      title: 'Delete all conversations?',
                      body:
                          'Every conversation, transcript, task and audio file on this phone will be deleted. This can\'t be undone.',
                      action: 'Delete all',
                    );
                    if (ok) await state.deleteAllConversations();
                  },
                ),
                const Divider(indent: 56),
                ListTile(
                  leading: const Icon(Icons.logout, color: VColors.error),
                  title: const Text('Log out', style: TextStyle(color: VColors.error)),
                  onTap: () async {
                    final ok = await _confirm(
                      context,
                      title: 'Log out?',
                      body:
                          'Your conversations are only stored on this phone, so logging out deletes them. This can\'t be undone.',
                      action: 'Log out and delete',
                    );
                    if (!ok || !context.mounted) return;
                    Navigator.of(context).popUntil((r) => r.isFirst);
                    await state.signOutAndErase();
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: VSpace.xl),
          Center(child: Text('${Copy.appName} · test build', style: VText.caption)),
        ],
      ),
    );
  }
}
