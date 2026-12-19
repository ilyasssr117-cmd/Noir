import 'package:flutter/material.dart';
import '../app_theme.dart';

class AppButton extends StatelessWidget {
  const AppButton({super.key, required this.label, required this.onPressed, this.icon, this.filled = true});
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool filled;
  @override
  Widget build(BuildContext context) {
    final child = Row(mainAxisSize: MainAxisSize.min, children: [
      if (icon != null) ...[Icon(icon, size: 18), const SizedBox(width: Gaps.sm)],
      Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
    ]);
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.button));
    return filled
        ? FilledButton(
            onPressed: onPressed,
            style: FilledButton.styleFrom(backgroundColor: AppColors.accentStrong, foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14), shape: shape),
            child: child)
        : OutlinedButton(
            onPressed: onPressed,
            style: OutlinedButton.styleFrom(foregroundColor: AppColors.textPrimary,
                side: BorderSide(color: AppColors.outline),
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14), shape: shape),
            child: child);
  }
}

class RoundIconButton extends StatelessWidget {
  const RoundIconButton({super.key, required this.icon, required this.onPressed, this.tooltip, this.dark = false});
  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final bool dark;
  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: tooltip, onPressed: onPressed,
        style: IconButton.styleFrom(
          backgroundColor: dark ? Colors.black.withValues(alpha: 0.45) : AppColors.surfaceHigh,
          foregroundColor: dark ? Colors.white : AppColors.textPrimary,
          minimumSize: const Size(44, 44),
        ),
        icon: Icon(icon, size: 20),
      );
}
