import 'package:tunomize/ui/core/desktop_hover.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/artist.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'package:tunomize/ui/core/edit_artist_dialog_widget.dart';

Future<bool?> showArtistEditDialog(BuildContext context, Artist artist) =>
    showDialog<bool>(
      context: context,
      builder: (_) => EditArtistDialogWidget(artist: artist),
    );

class ArtistEditActionWidget extends StatelessWidget {
  const ArtistEditActionWidget({
    super.key,
    required this.artistName,
    required this.child,
  });

  final String artistName;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Consumer<CollectionViewModel>(
      builder: (context, viewModel, _) {
        final artist = viewModel.artistByName(artistName);
        if (artist == null) return child;
        return Tooltip(
          message: 'Edit ${artist.name}',
          child: InkWell(
            hoverColor: Colors.transparent,
            mouseCursor: windowsClickCursor,
            borderRadius: BorderRadius.circular(4),
            onTap: () => showArtistEditDialog(context, artist),
            child: DesktopHover(radius: 6, child: child),
          ),
        );
      },
    );
  }
}
