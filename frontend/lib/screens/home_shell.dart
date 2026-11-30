import 'package:flutter/material.dart';

import '../app_scope.dart';
import 'anecdote_list_screen.dart';
import 'section_list_screen.dart';

/// Signed-in home: Sections and Anecdotes tabs.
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
    // Advisers, guidance and admins start on their sections; subject teachers on anecdotes.
    final tab = _tab ?? (user.isAdmin || user.isGuidance || user.advisedSections.isNotEmpty ? 0 : 1);

    return Scaffold(
      body: IndexedStack(index: tab, children: const [SectionListScreen(), AnecdoteListScreen()]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(key: Key('tab-sections'), icon: Icon(Icons.groups_outlined), selectedIcon: Icon(Icons.groups), label: 'Sections'),
          NavigationDestination(key: Key('tab-anecdotes'), icon: Icon(Icons.notes_outlined), selectedIcon: Icon(Icons.notes), label: 'Anecdotes'),
        ],
      ),
    );
  }
}
