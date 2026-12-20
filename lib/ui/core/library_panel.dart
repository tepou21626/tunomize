import 'package:material_ui/material_ui.dart';

/// A translucent panel over the music background, using the app's card shape.
class LibraryPanel extends StatelessWidget {
  const LibraryPanel({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      color: colors.surface.withValues(alpha: .55),
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      child: ListTileTheme.merge(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        selectedTileColor: colors.secondaryContainer.withValues(alpha: .72),
        selectedColor: colors.onSecondaryContainer,
        child: child,
      ),
    );
  }
}
