import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../screens/accounts_screen.dart';
import '../screens/audit_log_screen.dart';
import '../screens/sf1_import_screen.dart';
import '../screens/stats_screen.dart';
import 'change_password_dialog.dart';

/// The account icon in the app bar: who is signed in, admin tools, sign out.
class AccountMenu extends StatelessWidget {
  const AccountMenu({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = AppScope.of(context).auth;
    final user = auth.user!;
    return PopupMenuButton<String>(
      key: const Key('account-menu'),
      icon: const Icon(Icons.account_circle),
      onSelected: (v) {
        if (v == 'signout') _signOut(context);
        if (v == 'sf1') Navigator.of(context).push(MaterialPageRoute(builder: (_) => const Sf1ImportScreen()));
        if (v == 'password') _changePassword(context);
        if (v == 'audit') Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AuditLogScreen()));
        if (v == 'accounts') Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AccountsScreen()));
        if (v == 'stats') Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StatsScreen()));
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          enabled: false,
          child: Text(
            '${user.name}\n${user.roleLabel}'
            '${user.advisedSections.isNotEmpty ? ' · Adviser of ${user.advisedSections.join(', ')}' : ''}',
          ),
        ),
        // Import is web-only: the phone app syncs and uploads, it does not set up the school year.
        if (user.isAdmin && AppScope.of(context).sync == null)
          const PopupMenuItem(value: 'sf1', child: Text('Import SF1 class list')),
        if (user.isAdmin) const PopupMenuItem(value: 'accounts', child: Text('Manage accounts')),
        if (user.isAdmin) const PopupMenuItem(value: 'audit', child: Text('Audit log')),
        if (user.isAdmin || user.isGuidance || user.advisedSections.isNotEmpty)
          const PopupMenuItem(value: 'stats', child: Text('Statistics')),
        const PopupMenuItem(value: 'password', child: Text('Change password')),
        const PopupMenuItem(value: 'signout', child: Text('Sign out')),
      ],
    );
  }

  Future<void> _signOut(BuildContext context) async {
    final scope = AppScope.of(context);
    final sync = scope.sync;
    if (sync != null) {
      final pending = sync.pending;
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Sign out?'),
          content: Text(
            'Signing out makes Anecnotes unusable offline on this phone until you sign in again with an '
            'internet connection.'
            '${pending > 0 ? '\n\n$pending record(s) have not reached the server and will be deleted. '
                    'Connect and tap "Sync now" first.' : ''}',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            FilledButton(
              key: const Key('confirm-signout'),
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Sign out'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    await scope.auth.signOut();
  }

  Future<void> _changePassword(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final changed = await showDialog<bool>(context: context, builder: (_) => const ChangePasswordDialog());
    if (changed == true) {
      messenger.showSnackBar(const SnackBar(content: Text('Password changed. Your other devices were signed out.')));
    }
  }
}
