import 'package:flutter/material.dart';

import 'substitute_texts.dart';

/// The three tabs of the substitute app.
enum SubstituteTab { day, shifts, profile }

/// The frame around the substitute screens (step 9B): the page, and the
/// bottom navigation with Dagen, Mine oppdrag and Profil. Knows nothing of
/// the router: the app says which tab is shown and where a tap goes.
class SubstituteShell extends StatelessWidget {
  const SubstituteShell({
    super.key,
    required this.tab,
    required this.onSelect,
    required this.child,
  });

  final SubstituteTab tab;
  final ValueChanged<SubstituteTab> onSelect;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(bottom: false, child: child),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab.index,
        onDestinationSelected: (i) => onSelect(SubstituteTab.values[i]),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.today_outlined),
            selectedIcon: Icon(Icons.today),
            label: SubstituteTexts.navDay,
          ),
          NavigationDestination(
            icon: Icon(Icons.work_outline),
            selectedIcon: Icon(Icons.work),
            label: SubstituteTexts.navShifts,
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: SubstituteTexts.navProfile,
          ),
        ],
      ),
    );
  }
}
