import 'package:tunomize/ui/core/desktop_hover.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/album.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'package:tunomize/ui/core/edit_album_dialog_widget.dart';

Future<bool?> showAlbumEditDialog(BuildContext context, Album album) =>
    showDialog<bool>(
      context: context,
      builder: (_) => EditAlbumDialogWidget(album: album),
    );

class AlbumEditActionWidget extends StatelessWidget {
  const AlbumEditActionWidget({
    super.key,
    required this.albumName,
    required this.child,
  });

  final String albumName;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Consumer<CollectionViewModel>(
      builder: (context, viewModel, _) {
        final album = viewModel.albumByName(albumName);
        if (album == null) return child;
        return Tooltip(
          message: 'Edit ${album.name}',
          child: InkWell(
            hoverColor: Colors.transparent,
            mouseCursor: windowsClickCursor,
            borderRadius: BorderRadius.circular(4),
            onTap: () => showAlbumEditDialog(context, album),
            child: DesktopHover(radius: 6, child: child),
          ),
        );
      },
    );
  }
}
