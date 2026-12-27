import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/ui/home/widgets/music_background.dart';
import 'package:tunomize/ui/player/player_view_model.dart';
import 'library_panel.dart';
import 'section_title.dart';

/// Keeps pushed library pages on the same canvas as the main navigation.
class LibraryPage extends StatelessWidget {
  const LibraryPage({
    super.key,
    required this.title,
    required this.icon,
    required this.body,
    this.actions,
    this.automaticallyImplyLeading = true,
  });

  final String title;
  final IconData icon;
  final Widget body;
  final List<Widget>? actions;
  final bool automaticallyImplyLeading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: automaticallyImplyLeading,
        titleSpacing: 8,
        title: SectionTitle(title, icon),
        actions: actions,
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (context.watch<PlayerViewModel?>() != null)
            const MusicBackground(),
          SafeArea(
            top: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 960),
                child: ExpansionTileTheme(
                  data: theme.expansionTileTheme.copyWith(
                    shape: const Border(),
                    collapsedShape: const Border(),
                    backgroundColor: Colors.transparent,
                    collapsedBackgroundColor: Colors.transparent,
                  ),
                  child: body,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class LibrarySection extends StatelessWidget {
  const LibrarySection(
    this.title,
    this.icon, {
    super.key,
    required this.children,
    this.alternate = false,
  });

  final String title;
  final IconData icon;
  final bool alternate;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LibraryPanel(
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(title, icon, alternate: alternate),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    ),
  );
}
