import 'package:material_ui/material_ui.dart';

class MainDrawer extends StatelessWidget {
  final int selectedIndex;
  final void Function(int) onItemClicked;

  const MainDrawer({
    super.key,
    required this.selectedIndex,
    required this.onItemClicked,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Drawer(
      backgroundColor: colors.surface,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 16, 14, 16),
        children: [
          Container(
            height: 154,
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF7156E8), Color(0xFFB879D9)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(24),
            ),
            child: const Align(
              alignment: Alignment.bottomLeft,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Icon(Icons.graphic_eq_rounded, color: Colors.white, size: 32),
                  SizedBox(height: 10),
                  Text(
                    'tunomize',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 22,
                    ),
                  ),
                ],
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
            label: 'Collection',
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
        ],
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
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        selected: selected,
        selectedTileColor: colors.primaryContainer,
        leading: Icon(
          icon,
          color: selected ? colors.primary : colors.onSurfaceVariant,
        ),
        title: Text(
          label,
          style: TextStyle(
            color: selected ? colors.primary : colors.onSurface,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
        onTap: onTap,
      ),
    );
  }
}
