import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../widgets/bottom_nav.dart';
import 'ask_screen.dart';
import 'home_screen.dart';
import 'memory_screen.dart';
import 'recording_screen.dart';
import 'tasks_screen.dart';

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _index = 0;
  final _memorySearch = FocusNode();

  void _go(int i, {bool focusSearch = false}) {
    setState(() => _index = i);
    if (focusSearch) WidgetsBinding.instance.addPostFrameCallback((_) => _memorySearch.requestFocus());
  }

  @override
  void dispose() {
    _memorySearch.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          HomeScreen(onSeeAllTasks: () => _go(3), onSeeAllConversations: () => _go(1), onSearch: () => _go(1, focusSearch: true)),
          MemoryScreen(searchFocus: _memorySearch),
          const AskScreen(),
          const TasksScreen(),
        ],
      ),
      bottomNavigationBar: VBottomNav(
        index: _index,
        onTap: _go,
        tasksBadge: state.dueTodayCount,
        onRecord: () =>
            Navigator.of(context).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const RecordingScreen())),
      ),
    );
  }
}
