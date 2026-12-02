import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../auth/auth_cubit.dart';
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

/// Mine oppdrag and Profil until step 9B2. The profile has the logout.
class SubstitutePlaceholder extends StatelessWidget {
  const SubstitutePlaceholder({super.key, required this.tab});

  final SubstituteTab tab;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final (title, body) = switch (tab) {
      SubstituteTab.day => (SubstituteTexts.navDay, ''),
      SubstituteTab.shifts => (
        SubstituteTexts.navShifts,
        SubstituteTexts.comingShifts,
      ),
      SubstituteTab.profile => (
        SubstituteTexts.navProfile,
        SubstituteTexts.comingProfile,
      ),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: text.displaySmall),
          const SizedBox(height: 8),
          Text(body, style: text.bodyLarge),
          const Spacer(),
          if (tab == SubstituteTab.profile)
            OutlinedButton(
              onPressed: () => context.read<AuthCubit>().signOut(),
              child: const Text(SubstituteTexts.signOut),
            ),
        ],
      ),
    );
  }
}
