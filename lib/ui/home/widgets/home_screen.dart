import 'package:tunomize/ui/core/navigation_switcher.dart';
import 'package:tunomize/ui/core/tunomize_brand.dart';
import 'package:tunomize/data/services/studio_preview.dart';
import 'package:tunomize/ui/studio/studio_screen.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'package:tunomize/ui/player/widgets/queue_screen.dart';
import 'package:tunomize/ui/core/playback_motion.dart';
import 'package:tunomize/ui/core/desktop_hover.dart';
import 'home_landing.dart';
import 'music_background.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/data/repositories/playback_repository.dart';

import 'package:tunomize/assets/constants.dart' as constants;
import 'package:tunomize/ui/collection/widgets/collection_screen.dart';
import 'package:tunomize/ui/core/main_drawer.dart';
import 'package:tunomize/ui/player/widgets/player_screen.dart';
import 'package:tunomize/ui/settings/widgets/settings_screen.dart';
import 'package:tunomize/ui/settings/settings_view_model.dart';
import 'package:tunomize/ui/playlists/widgets/playlists_screen.dart';

Widget _pressMotion(
  BuildContext context,
  Set<WidgetState> states,
  Widget? child,
) {
  final down = states.contains(WidgetState.pressed);
  final hover =
      states.contains(WidgetState.hovered) &&
      !states.contains(WidgetState.disabled);
  final duration = motionDuration(
    context,
    down
        ? 65
        : hover
        ? 140
        : 180,
  );
  return AnimatedScale(
    scale: down
        ? 0.84
        : hover
        ? 1.06
        : 1,
    duration: duration,
    curve: hover ? Curves.easeOutCubic : Curves.easeOutBack,
    child: AnimatedOpacity(
      opacity: down ? 0.58 : 1,
      duration: duration,
      child: child,
    ),
  );
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  // This widget is the root of your application.
  @override
  Widget build(BuildContext context) {
    return Consumer<SettingsViewModel>(
      builder: (context, settings, _) => MaterialApp(
        title: constants.APP_NAME,
        theme: appTheme(settings.seed, Brightness.light),
        darkTheme: appTheme(settings.seed, Brightness.dark),
        themeMode: settings.themeMode,
        home: const HomePage(title: constants.APP_NAME),
      ),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.title});

  // This widget is the home page of your application. It is stateful, meaning
  // that it has a State object (defined below) that contains fields that affect
  // how it looks.

  // This class is the configuration for the state. It holds the values (in this
  // case the title) provided by the parent (in this case the App widget) and
  // used by the build method of the State. Fields in a Widget subclass are
  // always marked "final".

  final String title;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  int _tab = 0;
  int _jump = 0;
  String? _initialGenre;
  void _openCollection(int tab, String name) {
    final library = context.read<CollectionViewModel>();
    if (tab == 1) {
      library.openArtist(name);
    } else if (tab == 2) {
      library.openAlbum(name);
    }
    setState(() {
      _tab = tab;
      _initialGenre = tab == 3 ? name : null;
      _jump++;
      _selectedIndex = 1;
    });
  }

  int _selectedIndex = 0;
  int? _selectedPlaylistId;
  bool _isPlayerPanelExpanded = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      context.read<PlaybackRepository>().savePlaybackState();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _openPlaylist(int id) => setState(() {
    _selectedPlaylistId = id;
    _selectedIndex = 3;
  });

  void _onItemClicked(int index) {
    setState(() {
      _tab = 0;
      _initialGenre = null;
      if (index == 3) _selectedPlaylistId = null;
      _selectedIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 68,
        leadingWidth: 68,
        titleSpacing: 4,
        backgroundColor: colors.surfaceContainerLow,
        shape: Border(bottom: BorderSide(color: colors.outlineVariant)),
        title: DesktopHover(
          radius: 10,
          overlay: false,
          child: InkWell(
            hoverDuration: hoverDuration(context),
            mouseCursor: windowsClickCursor,
            borderRadius: BorderRadius.circular(10),
            onTap: () => _onItemClicked(0),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: TunomizeBrand(widget.title),
            ),
          ),
        ),
        leading: Builder(
          builder: (context) {
            return Center(
              child: IconButton(
                tooltip: MaterialLocalizations.of(context).openAppDrawerTooltip,
                style: IconButton.styleFrom(
                  backgroundColor: colors.primaryContainer,
                  foregroundColor: colors.onPrimaryContainer,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.menu),
                onPressed: () {
                  Scaffold.of(context).openDrawer();
                },
              ),
            );
          },
        ),
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MusicBackground(
            preview: _selectedIndex == 5 ? context.read<StudioPreview>() : null,
          ),
          Provider<OpenCollection>.value(
            value: _openCollection,
            child: Column(
              children: [
                Expanded(
                  child: NavigationSwitcher(
                    child: switch (_selectedIndex) {
                      5 => const StudioScreen(),
                      4 => const QueueScreen(),
                      1 => CollectionScreen(
                        key: ValueKey(_jump),
                        tab: _tab,
                        initialGenre: _initialGenre,
                      ),
                      2 => const SettingsScreen(),
                      3 => PlaylistsScreen(
                        key: ValueKey(_selectedPlaylistId),
                        selectedPlaylistId: _selectedPlaylistId,
                      ),
                      _ => HomeLanding(
                        onNavigate: _onItemClicked,
                        onPlaylist: _openPlaylist,
                      ),
                    },
                  ),
                ),
                PlayerScreen(
                  isExpanded: _isPlayerPanelExpanded,
                  onPlaylistSelected: _openPlaylist,
                  onToggleExpanded: () => setState(() {
                    _isPlayerPanelExpanded = !_isPlayerPanelExpanded;
                  }),
                ),
              ],
            ),
          ),
        ],
      ),
      drawer: MainDrawer(
        selectedIndex: _selectedIndex,
        onItemClicked: _onItemClicked,
      ),
    );
  }
}

ThemeData appTheme(Color seed, Brightness brightness) {
  final colors = ColorScheme.fromSeed(seedColor: seed, brightness: brightness);
  final cursor = windowsClickCursor;
  final motion = ButtonStyle(
    mouseCursor: cursor,
    foregroundBuilder: _pressMotion,
  );
  final hover = cursor == null ? null : colors.primary.withValues(alpha: .11);
  return ThemeData(
    colorScheme: colors,
    brightness: brightness,
    useMaterial3: true,
    hoverColor: hover,
    iconButtonTheme: IconButtonThemeData(style: motion),
    filledButtonTheme: FilledButtonThemeData(style: motion),
    textButtonTheme: cursor == null ? null : TextButtonThemeData(style: motion),
    outlinedButtonTheme: cursor == null
        ? null
        : OutlinedButtonThemeData(style: motion),
    popupMenuTheme: PopupMenuThemeData(mouseCursor: cursor),
    switchTheme: SwitchThemeData(mouseCursor: cursor),
    scaffoldBackgroundColor: colors.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: colors.surface.withValues(alpha: .55),
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: colors.onSurface,
        fontSize: 22,
        fontWeight: FontWeight.w800,
      ),
    ),
    cardTheme: CardThemeData(
      color: colors.surfaceContainerLow,
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    tabBarTheme: TabBarThemeData(
      dividerColor: Colors.transparent,
      overlayColor: hover == null
          ? null
          : WidgetStateProperty.resolveWith(
              (states) =>
                  states.contains(WidgetState.hovered) &&
                      !states.contains(WidgetState.pressed)
                  ? hover
                  : null,
            ),
    ),
  );
}
