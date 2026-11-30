import 'package:flutter/material.dart';

import '../app_scope.dart';
import 'anecdote_list_screen.dart';
import 'flags_screen.dart';
import 'section_list_screen.dart';

/// Signed-in home: Sections and Anecdotes tabs, plus Flags for guidance and admins.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int? _tab;

  @override
  Widget build(BuildContext context) {
    final user = AppScope.of(context).auth.user!;
    final reviewsFlags = user.isAdmin || user.isGuidance;
    // Advisers, guidance and admins start on their sections; subject teachers on anecdotes.
    final tab = _tab ?? (reviewsFlags || user.advisedSections.isNotEmpty ? 0 : 1);

    return Scaffold(
      body: IndexedStack(
        index: tab,
        children: [const SectionListScreen(), const AnecdoteListScreen(), if (reviewsFlags) const FlagListScreen()],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          const NavigationDestination(
            key: Key('tab-sections'),
            icon: Icon(Icons.groups_outlined),
            selectedIcon: Icon(Icons.groups),
            label: 'Sections',
          ),
          const NavigationDestination(
            key: Key('tab-anecdotes'),
            icon: Icon(Icons.notes_outlined),
            selectedIcon: Icon(Icons.notes),
            label: 'Anecdotes',
          ),
          if (reviewsFlags)
            const NavigationDestination(
              key: Key('tab-flags'),
              icon: Icon(Icons.flag_outlined),
              selectedIcon: Icon(Icons.flag),
              label: 'Flags',
            ),
        ],
      ),
    );
  }
}
