import 'package:tunomize/ui/core/overflow_label.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tunomize/ui/core/desktop_hover.dart';

class HomeTile extends StatelessWidget {
  const HomeTile({
    super.key,
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailing = Icons.chevron_right_rounded,
  });
  final Widget leading;
  final String title;
  final Widget subtitle;
  final VoidCallback onTap;
  final IconData trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DesktopHover.item(
      child: Material(
        color: theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          mouseCursor: SystemMouseCursors.click,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12),
          leading: leading,
          title: OverflowLabel(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium,
          ),
          subtitle: subtitle,
          trailing: Icon(trailing, color: theme.colorScheme.primary),
          onTap: onTap,
        ),
      ),
    );
  }
}
