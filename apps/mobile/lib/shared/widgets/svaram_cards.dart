import 'package:flutter/material.dart';
import '../../core/theme/svaram_theme.dart';

class SvaramSectionCard extends StatelessWidget {
  const SvaramSectionCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: padding,
        child: child,
      ),
    );
  }
}

class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    required this.isReady,
  });

  final String label;
  final bool isReady;

  @override
  Widget build(BuildContext context) {
    final color = isReady ? SvaramTheme.successGreen : SvaramTheme.textSecondary;
    final bg = isReady ? const Color(0xFFDCFCE7) : const Color(0xFFF1F1F5);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
