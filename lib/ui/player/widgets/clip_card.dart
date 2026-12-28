part of 'clips_dialog.dart';

class _ClipCard extends StatelessWidget {
  const _ClipCard({
    super.key,
    required this.available,
    required this.active,
    required this.child,
    this.selected = false,
  });
  final bool available, active, selected;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final card = Card(
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.symmetric(vertical: 5),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: active
            ? BorderSide(color: colors.primary, width: 2)
            : BorderSide.none,
      ),
      color: selected
          ? colors.secondaryContainer
          : active
          ? Color.alphaBlend(
              colors.primary.withValues(alpha: .10),
              colors.surface,
            )
          : colors.surface,
      child: ListTileTheme(
        contentPadding: const EdgeInsetsDirectional.only(start: 14, end: 8),
        minVerticalPadding: 10,
        horizontalTitleGap: 12,
        selectedColor: colors.onSecondaryContainer,
        child: child,
      ),
    );
    return available ? DesktopHover.item(child: card) : card;
  }
}

class _ClipIcon extends StatelessWidget {
  const _ClipIcon({
    required this.available,
    required this.active,
    this.preview = false,
    this.order,
  });
  final bool available, active, preview;
  final int? order;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final picked = order != null;
    final ink = !available
        ? colors.onSurfaceVariant
        : picked
        ? colors.onPrimary
        : colors.onPrimaryContainer;
    return Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: !available
            ? colors.surfaceContainerHighest
            : picked
            ? colors.primary
            : colors.primaryContainer,
      ),
      child: picked
          ? Text(
              '$order',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(color: ink),
            )
          : Icon(
              !available
                  ? Icons.warning_amber_rounded
                  : active
                  ? (preview ? Icons.stop_rounded : Icons.equalizer_rounded)
                  : Icons.play_arrow_rounded,
              color: ink,
            ),
    );
  }
}

class _MenuLabel extends StatelessWidget {
  const _MenuLabel(this.icon, this.label);
  final IconData icon;
  final String label;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: theme.colorScheme.primary),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelLarge,
              ),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.arrow_drop_down_rounded, size: 20),
          ],
        ),
      ),
    );
  }
}
