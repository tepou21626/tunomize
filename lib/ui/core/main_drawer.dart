import 'package:tunomize/data/services/studio_preview.dart';
import 'package:tunomize/ui/core/brand_surface.dart';
import 'package:tunomize/ui/core/section_reveal.dart';
import 'tunomize_brand.dart';
import 'package:tunomize/assets/constants.dart' show APP_NAME;
import 'package:material_ui/material_ui.dart';

class MainDrawer extends StatelessWidget {
  final int selectedIndex;
  final StudioPreview? preview;
  final void Function(int) onItemClicked;

  const MainDrawer({
    super.key,
    required this.selectedIndex,
    this.preview,
    required this.onItemClicked,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Drawer(
      backgroundColor: colors.surfaceContainerLow,
      child: SafeArea(
        child: SectionReveal(
          builder: (reveal) => ListView(
            padding: const EdgeInsets.fromLTRB(14, 16, 14, 16),
            children: <Widget>[
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: BrandSurface(
                  preview: preview,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16, vertical: 20),
                    child: TunomizeBrand(APP_NAME),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              _DrawerItem(
                icon: Icons.home_rounded,
                label: 'Home',
                selected: selectedIndex == 0,
                onTap: () => _select(context, 0),
              ),
              _DrawerItem(
                icon: Icons.library_music_rounded,
                label: 'Library',
                selected: selectedIndex == 1,
                onTap: () => _select(context, 1),
              ),
              _DrawerItem(
                icon: Icons.format_list_numbered_rounded,
                label: 'Play queue',
                selected: selectedIndex == 4,
                onTap: () => _select(context, 4),
              ),
              _DrawerItem(
                icon: Icons.queue_music_rounded,
                label: 'Playlists',
                selected: selectedIndex == 3,
                onTap: () => _select(context, 3),
              ),
              _DrawerItem(
                icon: Icons.graphic_eq_rounded,
                label: 'Studio',
                selected: selectedIndex == 5,
                onTap: () => _select(context, 5),
              ),
              const Divider(height: 28),
              _DrawerItem(
                icon: Icons.folder_copy_outlined,
                label: 'Library tools',
                selected: selectedIndex == 6,
                onTap: () => _select(context, 6),
              ),
              _DrawerItem(
                icon: Icons.tune_rounded,
                label: 'Settings',
                selected: selectedIndex == 2,
                onTap: () => _select(context, 2),
              ),
              const SizedBox(height: 18),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Text(
                  'MADE FOR YOUR MOMENTS',
                  style: TextStyle(
                    color: colors.primary.withValues(alpha: 0.65),
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
            ].indexed.map((e) => reveal(e.$1 ~/ 2, e.$2)).toList(),
          ),
        ),
      ),
    );
  }

  void _select(BuildContext context, int index) {
    onItemClicked(index);
    Navigator.pop(context);
  }
}

class _DrawerItem extends StatelessWidget {
  const _DrawerItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Material(
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.circular(16),
        color: selected ? colors.primary : Colors.transparent,
        child: ListTile(
          mouseCursor: SystemMouseCursors.click,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          selected: selected,
          trailing: selected
              ? Icon(
                  Icons.graphic_eq_rounded,
                  color: colors.onPrimary,
                  size: 20,
                )
              : null,
          leading: Icon(
            icon,
            color: selected ? colors.onPrimary : colors.onSurfaceVariant,
          ),
          title: Text(
            label,
            style: TextStyle(
              color: selected ? colors.onPrimary : colors.onSurface,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
          onTap: onTap,
        ),
      ),
    );
  }
}
