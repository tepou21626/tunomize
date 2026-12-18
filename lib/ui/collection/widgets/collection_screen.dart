import 'package:material_ui/material_ui.dart';
import 'package:tunomize/ui/collection/widgets/artist_views.dart';
import 'package:tunomize/ui/collection/widgets/album_views.dart';
import 'package:tunomize/ui/collection/widgets/track_list_view.dart';

class CollectionScreen extends StatelessWidget {
  const CollectionScreen({super.key, this.tab = 0});
  final int tab;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      initialIndex: tab,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: const Text('Your library'),
          bottom: const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.music_note_rounded), text: 'Songs'),
              Tab(icon: Icon(Icons.person_rounded), text: 'Artists'),
              Tab(icon: Icon(Icons.album_rounded), text: 'Albums'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            TrackListView(),
            const ArtistTabView(),
            const AlbumTabView(),
          ],
        ),
      ),
    );
  }
}

typedef OpenCollection = void Function(int tab, String name);
