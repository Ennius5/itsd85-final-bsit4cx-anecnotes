import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../screens/sf1_import_screen.dart';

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
        if (v == 'signout') auth.signOut();
        if (v == 'sf1') Navigator.of(context).push(MaterialPageRoute(builder: (_) => const Sf1ImportScreen()));
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          enabled: false,
          child: Text('${user.name}\n${user.roleLabel}'
              '${user.advisedSections.isNotEmpty ? ' · Adviser of ${user.advisedSections.join(', ')}' : ''}'),
        ),
        if (user.isAdmin) const PopupMenuItem(value: 'sf1', child: Text('Import SF1 class list')),
        const PopupMenuItem(value: 'signout', child: Text('Sign out')),
      ],
    );
  }
}
