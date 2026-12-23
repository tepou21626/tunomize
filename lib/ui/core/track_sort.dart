import 'package:tunomize/ui/core/overflow_label.dart';
import 'package:tunomize/data/services/options.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tunomize/domain/models/track.dart';

enum PlaylistSort { original, title, year, added }

List<Track> sortedPlaylist(List<Track> source, PlaylistSort sort) {
  if (sort == PlaylistSort.original) return source;
  final titles = {for (final song in source) song.path: sortKey(song.title)};
  return [...source]..sort((a, b) {
    final result = switch (sort) {
      PlaylistSort.year => (a.year?.year ?? 10000).compareTo(
        b.year?.year ?? 10000,
      ),
      PlaylistSort.added => b.addedAt.compareTo(a.addedAt),
      _ => 0,
    };
    if (result != 0) return result;
    final title = titles[a.path]!.compareTo(titles[b.path]!);
    return title == 0 ? a.path.compareTo(b.path) : title;
  });
}

class TrackSortButton extends StatelessWidget {
  const TrackSortButton({
    super.key,
    required this.labels,
    required this.sort,
    required this.tooltip,
    required this.onSelected,
  });
  final Map<PlaylistSort, String> labels;
  final PlaylistSort sort;
  final String tooltip;
  final ValueChanged<PlaylistSort> onSelected;
  @override
  Widget build(BuildContext context) => MenuAnchor(
    menuChildren: [
      for (final entry in labels.entries)
        MenuItemButton(
          leadingIcon: Icon(entry.key == sort ? Icons.check : null),
          onPressed: () => onSelected(entry.key),
          child: Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Text(entry.value),
          ),
        ),
    ],
    builder: (context, controller, _) => Tooltip(
      message: tooltip,
      child: FilledButton.tonalIcon(
        icon: const Icon(Icons.sort),
        label: OverflowLabel(
          labels[sort]!,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        onPressed: () =>
            controller.isOpen ? controller.close() : controller.open(),
      ),
    ),
  );
}
