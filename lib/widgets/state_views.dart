import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import '../app_theme.dart';
import 'app_button.dart';

class Spinner extends StatelessWidget {
  const Spinner({super.key, this.size = 36, this.color});
  final double size;
  final Color? color;
  @override
  Widget build(BuildContext context) =>
      CupertinoActivityIndicator(radius: size / 2.4, color: color ?? AppColors.accentForeground);
}

class EmptyView extends StatelessWidget {
  const EmptyView({super.key, required this.icon, required this.title, this.message, this.actionLabel, this.onAction});
  final IconData icon;
  final String title;
  final String? message, actionLabel;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(Gaps.xl),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 72, height: 72,
              decoration: BoxDecoration(color: AppColors.accentSoft, borderRadius: BorderRadius.circular(24)),
              child: Icon(icon, size: 32, color: AppColors.accentForeground),
            ),
            const SizedBox(height: Gaps.lg),
            Text(title, style: AppText.headline, textAlign: TextAlign.center),
            if (message != null) ...[
              const SizedBox(height: Gaps.sm),
              Text(message!, style: AppText.body, textAlign: TextAlign.center),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: Gaps.lg),
              AppButton(label: actionLabel!, onPressed: onAction),
            ],
          ]),
        ),
      );
}

/// Shimmer-less skeleton grid while first results stream in.
class SkeletonGrid extends StatelessWidget {
  const SkeletonGrid({super.key});
  @override
  Widget build(BuildContext context) {
    final cols = videoGridColumns(context);
    return GridView.builder(
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(context.hMargin, Gaps.md, context.hMargin, 120),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: cols, mainAxisSpacing: 14, crossAxisSpacing: 14, childAspectRatio: 0.98),
      itemCount: 8,
      itemBuilder: (_, __) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        AspectRatio(aspectRatio: 16 / 9, child: DecoratedBox(
          decoration: BoxDecoration(color: AppColors.surfaceHigh, borderRadius: BorderRadius.circular(Radii.card)))),
        const SizedBox(height: 10),
        Container(height: 13, decoration: BoxDecoration(color: AppColors.surfaceHigh, borderRadius: BorderRadius.circular(6))),
        const SizedBox(height: 6),
        FractionallySizedBox(widthFactor: 0.6, child: Container(height: 13,
            decoration: BoxDecoration(color: AppColors.surfaceHigh, borderRadius: BorderRadius.circular(6)))),
      ]),
    );
  }
}
