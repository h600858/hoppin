import 'package:flutter/material.dart';

import '../theme/innhopp_theme.dart';

// Small pieces the substitute screens share (step 9B2): the white card with
// a small label on top, the label chip, and the error with a retry button.

/// A white card, optionally with a small uppercase label on top.
class InfoCard extends StatelessWidget {
  const InfoCard({super.key, this.label, required this.children});

  final String? label;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final label = this.label;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: InnhoppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: InnhoppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (label != null) ...[
            Text(
              label.toUpperCase(),
              style: text.labelMedium?.copyWith(color: InnhoppColors.inkMuted),
            ),
            const SizedBox(height: 10),
          ],
          ...children,
        ],
      ),
    );
  }
}

/// A rounded label, such as «Bekreftet» or «Matematikk 1 til 7».
class LabelChip extends StatelessWidget {
  const LabelChip({
    super.key,
    required this.text,
    this.background = InnhoppColors.primarySoft,
    this.foreground = InnhoppColors.primaryPressed,
  });

  final String text;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        text,
        style: Theme.of(
          context,
        ).textTheme.labelMedium?.copyWith(color: foreground),
      ),
    );
  }
}

/// A line of a fact: the label on the left, the value on the right.
class FactRow extends StatelessWidget {
  const FactRow({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label, style: text.bodyLarge)),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

/// Something failed to load, with a way to try again.
class FailedMessage extends StatelessWidget {
  const FailedMessage({
    super.key,
    required this.text,
    required this.retryText,
    required this.onRetry,
  });

  final String text;
  final String retryText;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            text,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          const SizedBox(height: 16),
          OutlinedButton(onPressed: onRetry, child: Text(retryText)),
        ],
      ),
    );
  }
}
