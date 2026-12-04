import 'package:flutter/material.dart';

import '../substitute/formatting.dart';
import '../theme/innhopp_theme.dart';
import 'admin_texts.dart';

/// Where the menu can go.
enum AdminSection { today, escalations }

/// The frame around every page in admin web (step 11B): the dark menu on the
/// left from 1024 pixels, a drawer below that (decisions/0021, 6). Vikarer
/// and Regler come in step 11C; menu items that do not exist are not shown.
class AdminShell extends StatelessWidget {
  const AdminShell({
    super.key,
    required this.section,
    required this.schoolName,
    required this.adminName,
    required this.escalationCount,
    required this.onNavigate,
    required this.onSignOut,
    required this.child,
  });

  /// The page shown, or null for a page under one (an escalation).
  final AdminSection? section;
  final String schoolName;
  final String adminName;
  final int escalationCount;
  final void Function(AdminSection section) onNavigate;
  final VoidCallback onSignOut;
  final Widget child;

  static const wide = 1024.0;

  @override
  Widget build(BuildContext context) {
    final menu = _Menu(
      section: section,
      schoolName: schoolName,
      adminName: adminName,
      escalationCount: escalationCount,
      onNavigate: onNavigate,
      onSignOut: onSignOut,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= wide) {
          return Scaffold(
            body: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(width: 248, child: menu),
                Expanded(child: child),
              ],
            ),
          );
        }
        return Scaffold(
          appBar: AppBar(
            title: Text(schoolName.isEmpty ? AdminTexts.appName : schoolName),
          ),
          drawer: Drawer(
            backgroundColor: InnhoppColors.ink,
            child: Builder(
              builder:
                  (context) => _Menu(
                    section: section,
                    schoolName: schoolName,
                    adminName: adminName,
                    escalationCount: escalationCount,
                    onNavigate: (to) {
                      Navigator.of(context).pop();
                      onNavigate(to);
                    },
                    onSignOut: onSignOut,
                  ),
            ),
          ),
          body: child,
        );
      },
    );
  }
}

class _Menu extends StatelessWidget {
  const _Menu({
    required this.section,
    required this.schoolName,
    required this.adminName,
    required this.escalationCount,
    required this.onNavigate,
    required this.onSignOut,
  });

  final AdminSection? section;
  final String schoolName;
  final String adminName;
  final int escalationCount;
  final void Function(AdminSection section) onNavigate;
  final VoidCallback onSignOut;

  static const _soft = Color(0xFFA9C2B5);
  static const _itemColor = Color(0xFFD5E3DB);
  static const _selected = Color(0xFF24543E);
  static const _footer = Color(0xFF1E372B);

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Material(
      color: InnhoppColors.ink,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 28, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: InnhoppColors.headerGreen,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text(
                      'i',
                      style: text.titleMedium?.copyWith(
                        color: InnhoppColors.ink,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AdminTexts.appName,
                          style: text.titleMedium?.copyWith(
                            color: InnhoppColors.surface,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (schoolName.isNotEmpty)
                          Text(
                            schoolName,
                            style: text.bodySmall?.copyWith(color: _soft),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 28),
              _menuItem(
                context,
                AdminSection.today,
                Icons.calendar_today_outlined,
                AdminTexts.navToday,
              ),
              const SizedBox(height: 4),
              _menuItem(
                context,
                AdminSection.escalations,
                Icons.warning_amber_rounded,
                AdminTexts.navEscalations,
                badge: escalationCount,
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _footer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: InnhoppColors.primarySoft,
                      child: Text(
                        initialsOf(adminName),
                        style: text.labelLarge?.copyWith(
                          color: InnhoppColors.primaryPressed,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            adminName,
                            overflow: TextOverflow.ellipsis,
                            style: text.labelLarge?.copyWith(
                              color: InnhoppColors.surface,
                            ),
                          ),
                          Text(
                            AdminTexts.adminRole,
                            style: text.bodySmall?.copyWith(color: _soft),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: AdminTexts.signOut,
                      onPressed: onSignOut,
                      icon: const Icon(Icons.logout, color: _soft),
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

  Widget _menuItem(
    BuildContext context,
    AdminSection to,
    IconData icon,
    String label, {
    int badge = 0,
  }) {
    final selected = to == section;
    final text = Theme.of(context).textTheme;
    return Material(
      color: selected ? _selected : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        key: Key('nav-${to.name}'),
        borderRadius: BorderRadius.circular(10),
        onTap: () => onNavigate(to),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          child: Row(
            children: [
              Icon(
                icon,
                size: 18,
                color: selected ? InnhoppColors.surface : _itemColor,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: text.bodyLarge?.copyWith(
                    color: selected ? InnhoppColors.surface : _itemColor,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
              if (badge > 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: InnhoppColors.urgent,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    '$badge',
                    style: text.labelSmall?.copyWith(
                      color: InnhoppColors.surface,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
