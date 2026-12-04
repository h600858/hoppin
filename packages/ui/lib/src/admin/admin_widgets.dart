import 'package:domain/domain.dart';
import 'package:flutter/material.dart';

import '../substitute/substitute_widgets.dart';
import '../theme/innhopp_theme.dart';
import 'admin_texts.dart';

/// A white card with a border, as the sections of AdminOversikt.html.
class AdminCard extends StatelessWidget {
  const AdminCard({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: InnhoppColors.surface,
      border: Border.all(color: InnhoppColors.border),
      borderRadius: BorderRadius.circular(18),
    ),
    clipBehavior: Clip.antiAlias,
    child: child,
  );
}

/// The status of a shift, in capitals, in the colour of what it needs.
class ShiftStatusChip extends StatelessWidget {
  const ShiftStatusChip({super.key, required this.status});

  final ShiftStatus status;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = switch (status) {
      ShiftStatus.escalated => (InnhoppColors.urgent, InnhoppColors.surface),
      ShiftStatus.offering || ShiftStatus.claimed || ShiftStatus.pending => (
        InnhoppColors.urgentSoft,
        InnhoppColors.urgentText,
      ),
      ShiftStatus.confirmed ||
      ShiftStatus.completed ||
      ShiftStatus.manuallyAssigned => (
        InnhoppColors.primarySoft,
        InnhoppColors.primaryPressed,
      ),
      ShiftStatus.unfilled || ShiftStatus.withdrawn || ShiftStatus.cancelled =>
        (InnhoppColors.neutralSoft, InnhoppColors.neutralText),
    };
    return LabelChip(
      text: AdminTexts.statusLabel(status).toUpperCase(),
      background: background,
      foreground: foreground,
    );
  }
}

/// A small label in capitals above a section or a number.
class CapsLabel extends StatelessWidget {
  const CapsLabel(this.text, {super.key, this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: Theme.of(context).textTheme.labelMedium?.copyWith(
      color: color ?? InnhoppColors.inkMuted,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.6,
    ),
  );
}
