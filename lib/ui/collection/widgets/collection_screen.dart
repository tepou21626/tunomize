import 'package:flutter/material.dart';
import 'package:tunomize/ui/collection/widgets/track_list_view.dart';

class CollectionScreen extends StatelessWidget {
  const CollectionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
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
            _LibraryPlaceholder(
              icon: Icons.people_alt_rounded,
              title: 'Artists are on the way',
              subtitle: 'Your music collection is taking shape.',
            ),
            _LibraryPlaceholder(
              icon: Icons.album_rounded,
              title: 'Albums are on the way',
              subtitle: 'Your records will feel right at home here.',
            ),
          ],
        ),
      ),
    );
  }
}

class _LibraryPlaceholder extends StatelessWidget {
  const _LibraryPlaceholder({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [
                  Theme.of(context).colorScheme.primaryContainer,
                  Theme.of(context).colorScheme.tertiaryContainer,
                ],
              ),
            ),
            child: Icon(icon, size: 40, color: Theme.of(context).colorScheme.primary),
          ),
          const SizedBox(height: 20),
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(subtitle, textAlign: TextAlign.center),
        ],
      ),
    ),
  );
}
