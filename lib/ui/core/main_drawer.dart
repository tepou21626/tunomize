import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/playlists/playlist_view_model.dart';
import 'playback_motion.dart';
import 'package:tunomize/data/services/options.dart';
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
              for (final item in _secondary)
                _DrawerItem(
                  icon: item.icon,
                  label: item.label,
                  selected: selectedIndex == item.id,
                  onTap: () => _select(context, item.id),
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

const _base = [
  (id: 0, label: 'Home', icon: Icons.home_rounded),
  (id: 1, label: 'Collection', icon: Icons.library_music_rounded),
  (id: 3, label: 'Playlists', icon: Icons.queue_music_rounded),
  (id: 4, label: 'Queue', icon: Icons.format_list_numbered_rounded),
];
const _more = [
  (id: 7, label: 'Clips', icon: Icons.content_cut),
  (id: 5, label: 'Studio', icon: Icons.graphic_eq_rounded),
  (id: 6, label: 'Library tools', icon: Icons.folder_copy_outlined),
  (id: 2, label: 'Settings', icon: Icons.tune_rounded),
];

final shortcutNames = [_base.last.label, for (final item in _more) item.label];
typedef _Destination = ({int id, String label, IconData icon});
_Destination get _shortcut =>
    Option.shortcut.value == 0 ? _base.last : _more[Option.shortcut.value - 1];
List<_Destination> get _primary => [..._base.take(3), _shortcut];
List<_Destination> get _secondary => [
  for (final item in [_base.last, ..._more])
    if (item != _shortcut) item,
];

class MusicNavigation extends StatelessWidget {
  const MusicNavigation({
    super.key,
    required this.selectedIndex,
    required this.onItemClicked,
    this.sidebar = false,
    this.extended = false,
    this.width = 224,
    this.openPlaylist,
  });
  final int selectedIndex;
  final ValueChanged<int> onItemClicked;
  final bool sidebar, extended;
  final double width;
  final ValueChanged<int>? openPlaylist;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (sidebar) {
      final playlists = context.watch<PlaylistViewModel?>();
      return Material(
        color: colors.surfaceContainerLow,
        child: AnimatedSize(
          duration: motionDuration(context, 240),
          curve: Curves.easeInOutCubic,
          alignment: AlignmentDirectional.centerStart,
          child: SizedBox(
            width: extended ? width : 72,
            child: SafeArea(
              top: false,
              child: ListView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 12,
                ),
                children: [
                  for (final item in [..._primary, ..._secondary]) ...[
                    if (item == _secondary.first) const Divider(height: 28),
                    if (extended)
                      _DrawerItem(
                        icon: item.icon,
                        label: item.label,
                        selected: selectedIndex == item.id,
                        onTap: () => onItemClicked(item.id),
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: IconButton.filledTonal(
                          tooltip: item.label,
                          style: IconButton.styleFrom(
                            minimumSize: const Size.square(48),
                            backgroundColor: selectedIndex == item.id
                                ? colors.primary
                                : Colors.transparent,
                            foregroundColor: selectedIndex == item.id
                                ? colors.onPrimary
                                : colors.onSurfaceVariant,
                          ),
                          isSelected: selectedIndex == item.id,
                          icon: Icon(item.icon),
                          onPressed: () => onItemClicked(item.id),
                        ),
                      ),
                  ],
                  if (extended &&
                      playlists != null &&
                      playlists.userPlaylists.isNotEmpty) ...[
                    const Divider(),
                    const Padding(
                      padding: EdgeInsets.all(10),
                      child: Text('Drop songs into playlists'),
                    ),
                    for (final list in playlists.userPlaylists)
                      DragTarget<Track>(
                        onAcceptWithDetails: (d) async {
                          await playlists.addTrack(list, d.data);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Added to ${list.name}')),
                            );
                          }
                        },
                        builder: (_, items, _) => ListTile(
                          selected: items.isNotEmpty,
                          leading: const Icon(Icons.playlist_add),
                          title: Text(
                            list.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onTap: () => openPlaylist?.call(list.id),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    }
    return Material(
      color: colors.surfaceContainerLow,
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            for (final item in _primary)
              Expanded(
                child: Semantics(
                  selected: selectedIndex == item.id,
                  button: true,
                  child: InkWell(
                    mouseCursor: WidgetStateMouseCursor.clickable,
                    onTap: () => onItemClicked(item.id),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AnimatedContainer(
                            duration: motionDuration(context, 180),
                            width: 58,
                            height: 32,
                            decoration: BoxDecoration(
                              color: selectedIndex == item.id
                                  ? colors.secondaryContainer
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Icon(
                              item.icon,
                              color: selectedIndex == item.id
                                  ? colors.onSecondaryContainer
                                  : colors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Tooltip(
                            message: item.label,
                            excludeFromSemantics: true,
                            child: Text(
                              item.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.labelMedium
                                  ?.copyWith(
                                    color: selectedIndex == item.id
                                        ? colors.onSurface
                                        : colors.onSurfaceVariant,
                                    fontWeight: selectedIndex == item.id
                                        ? FontWeight.bold
                                        : FontWeight.w500,
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
