import 'genre_tab_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tunomize/ui/collection/widgets/artist_views.dart';
import 'package:tunomize/ui/collection/widgets/album_views.dart';
import 'package:tunomize/ui/collection/widgets/track_list_view.dart';

class CollectionScreen extends StatelessWidget {
  const CollectionScreen({super.key, this.tab = 0, this.initialGenre});
  final String? initialGenre;
  final int tab;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      initialIndex: tab,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          toolbarHeight: 0,
          bottom: const TabBar(
            padding: EdgeInsets.symmetric(horizontal: 8),
            indicatorPadding: EdgeInsets.symmetric(horizontal: 3, vertical: 4),
            splashBorderRadius: BorderRadius.all(Radius.circular(16)),
            labelPadding: EdgeInsets.symmetric(horizontal: 4),
            tabs: [
              Tab(icon: Icon(Icons.music_note_rounded), text: 'Songs'),
              Tab(icon: Icon(Icons.person_rounded), text: 'Artists'),
              Tab(icon: Icon(Icons.album_rounded), text: 'Albums'),
              Tab(
                icon: Icon(Icons.category_rounded),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('Genres & Tags'),
                ),
              ),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            TrackListView(key: const PageStorageKey("songs")),
            const ArtistTabView(key: PageStorageKey("artists")),
            const AlbumTabView(key: PageStorageKey("albums")),
            GenreTabView(
              key: const PageStorageKey("genres"),
              initialGenre: initialGenre,
            ),
          ],
        ),
      ),
    );
  }
}

typedef OpenCollection = void Function(int tab, String name);
