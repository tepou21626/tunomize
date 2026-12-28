import 'package:tunomize/ui/core/ui_metrics.dart';
import 'package:material_ui/material_ui.dart';

/// A common heading for sections that sit over the music background.
class SectionTitle extends StatelessWidget {
  const SectionTitle(
    this.title,
    this.icon, {
    super.key,
    this.alternate = false,
    this.count,
  });
  final String title;
  final IconData icon;
  final bool alternate;
  final int? count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final ink = alternate
        ? colors.onTertiaryContainer
        : colors.onPrimaryContainer;
    final fill = alternate ? colors.tertiaryContainer : colors.primaryContainer;
    return Semantics(
      header: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Padding(
              padding: const EdgeInsets.all(7),
              child: Icon(icon, size: 20, color: ink),
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              title,
              style: theme.textTheme.titleLarge?.merge(UiMetrics.heading),
            ),
          ),
          if (count != null) ...[
            const SizedBox(width: 10),
            DecoratedBox(
              decoration: ShapeDecoration(
                shape: const StadiumBorder(),
                color: colors.surfaceContainerHigh,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 3,
                ),
                child: Text(
                  '$count',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
