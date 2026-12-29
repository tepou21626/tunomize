import 'package:tunomize/ui/core/ui_metrics.dart';
import 'dart:async';
import 'package:tunomize/ui/player/widgets/clips_dialog.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/core/track_search_dialog.dart';
import 'package:tunomize/ui/core/brand_surface.dart';
import 'package:tunomize/data/services/options.dart';
import 'package:tunomize/ui/core/navigation_switcher.dart';
import 'package:tunomize/ui/core/tunomize_brand.dart';
import 'package:tunomize/data/services/studio_preview.dart';
import 'package:tunomize/ui/studio/appearance.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'package:tunomize/ui/player/widgets/queue_screen.dart';
import 'package:tunomize/ui/player/player_view_model.dart';
import 'play_pause_shortcut.dart';
import 'package:tunomize/ui/core/playback_motion.dart';
import 'package:tunomize/ui/core/desktop_hover.dart';
import 'home_landing.dart';
import 'package:tunomize/ui/library_tools/library_tools.dart';
import 'listening_stats.dart';
import 'package:tunomize/data/services/listening_log.dart';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:tunomize/ui/core/album_accent.dart';
import 'package:tunomize/ui/player/widgets/listening_screen.dart';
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
        ? 90
        : hover
        ? 120
        : 180,
  );
  return AnimatedScale(
    scale: down
        ? 0.96
        : hover
        ? 1.035
        : 1,
    duration: duration,
    curve: hover ? Curves.easeOutCubic : Curves.easeOutBack,
    child: AnimatedOpacity(
      opacity: down ? 0.82 : 1,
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
      builder: (context, settings, _) => ArtworkThemeBuilder(
        cover: settings.artworkTheme
            ? context.read<PlaybackRepository>().currentAlbumCover
            : null,
        builder: (context, accent) {
          final seed = accent ?? settings.seed;
          return MaterialApp(
            builder: (ctx, child) {
              final mq = MediaQuery.of(ctx);
              return MediaQuery(
                data: mq.copyWith(
                  disableAnimations:
                      mq.disableAnimations || !Option.motion.enabled,
                ),
                child: child!,
              );
            },
            themeAnimationCurve: Curves.easeInOutCubic,
            themeAnimationDuration: motionDuration(context, 420),
            title: constants.APP_NAME,
            theme: appTheme(seed, Brightness.light),
            darkTheme: appTheme(seed, Brightness.dark),
            themeMode: settings.themeMode,
            home: const HomePage(title: constants.APP_NAME),
          );
        },
      ),
    );
  }
}

// Keep MaterialApp mounted across theme toggles and rebuild it only when
// the sampled color changes, never for intermediate cover-loading events.
class ArtworkThemeBuilder extends StatefulWidget {
  const ArtworkThemeBuilder({
    super.key,
    required this.cover,
    required this.builder,
  });
  final ValueListenable<Uint8List?>? cover;
  final Widget Function(BuildContext, Color?) builder;

  @override
  State<ArtworkThemeBuilder> createState() => _ArtworkThemeBuilderState();
}

class _ArtworkThemeBuilderState extends State<ArtworkThemeBuilder> {
  Color? _accent;
  Timer? _fallback;

  @override
  void initState() {
    super.initState();
    widget.cover?.addListener(_update);
    _update();
  }

  @override
  void didUpdateWidget(ArtworkThemeBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cover == widget.cover) return;
    oldWidget.cover?.removeListener(_update);
    widget.cover?.addListener(_update);
    _update();
  }

  Future<void> _update() async {
    _fallback?.cancel();
    final source = widget.cover;
    if (source == null) {
      _accent = null;
      return;
    }
    final bytes = source.value;
    if (bytes == null || bytes.isEmpty) {
      if (_accent != null) {
        _fallback = Timer(const Duration(milliseconds: 250), () {
          setState(() => _accent = null);
        });
      }
      return;
    }
    final color = await coverColor(bytes);
    if (mounted && widget.cover?.value == bytes && _accent != color) {
      setState(() => _accent = color);
    }
  }

  @override
  void dispose() {
    _fallback?.cancel();
    widget.cover?.removeListener(_update);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _accent);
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
  static const _window = MethodChannel('tunomize/window');
  static const _navigation = MethodChannel('tunomize/navigation');
  PageRoute<void>? _playerRoute;

  Future<void> _openPlayer() async {
    final navigator = Navigator.of(context);
    final existing = _playerRoute;
    if (existing != null && existing.isActive) {
      navigator.popUntil((route) => route == existing);
      return;
    }
    final route = PageRouteBuilder<void>(
      transitionDuration: motionDuration(context, 380),
      reverseTransitionDuration: motionDuration(context, 280),
      pageBuilder: (_, _, _) => const ListeningScreen(),
      transitionsBuilder: (_, animation, _, child) {
        final eased = animation.drive(CurveTween(curve: Curves.easeOutCubic));
        return FadeTransition(
          opacity: eased,
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0, .08),
              end: Offset.zero,
            ).animate(eased),
            child: child,
          ),
        );
      },
    );
    _playerRoute = route;
    await navigator.push(route);
    if (_playerRoute == route) _playerRoute = null;
  }

  bool _compact = false;
  bool _pinned = false;
  Future<void> _restore() async {
    await _window.invokeMethod<void>('restore');
    if (mounted) {
      setState(() {
        _compact = false;
        _pinned = false;
      });
    }
  }

  Future<void> _action(String value) async {
    if (value == 'compact') {
      setState(() => _compact = true);
      try {
        await _window.invokeMethod<void>('compact');
      } on PlatformException {
        if (mounted) setState(() => _compact = false);
      }
    } else if (value == 'stats') {
      openStatistics(context);
    } else if (value == 'home') {
      await showDialog<void>(
        context: context,
        builder: (context) {
          final settings = context.watch<SettingsViewModel>();
          return SimpleDialog(
            title: const Text('Customize home'),
            children: [
              SizedBox(
                width: 340,
                child: ReorderableListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  buildDefaultDragHandles: false,
                  itemCount: settings.homeOrder.length,
                  onReorderItem: settings.reorderHome,
                  itemBuilder: (context, i) {
                    final name = settings.homeOrder[i];
                    final locked =
                        settings.visible(name) &&
                        settings.visibleHome.length == 1;
                    return ListTile(
                      key: ValueKey(name),
                      title: Text(name),
                      leading: Checkbox(
                        value: settings.visible(name),
                        onChanged: locked
                            ? null
                            : (_) => settings.toggleSection(name),
                      ),
                      trailing: ReorderableDragStartListener(
                        index: i,
                        child: const DesktopHover(
                          child: Padding(
                            padding: EdgeInsets.all(8),
                            child: Icon(Icons.drag_handle),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              TextButton(
                onPressed: settings.resetHome,
                child: const Text('Reset to default'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Done'),
              ),
            ],
          );
        },
      );
    } else {
      await _openPlayer();
    }
  }

  final _homeVisits = ValueNotifier<int>(0);
  late final _home = Consumer<SettingsViewModel>(
    builder: (context, settings, _) => HomeLanding(
      visits: _homeVisits,
      onCustomize: () => _action("home"),
      order: settings.visibleHome,
      onNavigate: _onItemClicked,
      onPlaylist: _openPlaylist,
    ),
  );
  CollectionScreen _collection = const CollectionScreen();
  PlaylistsScreen _playlists = const PlaylistsScreen();
  int _jump = 0;

  void _openCollection(int tab, String name) {
    final library = context.read<CollectionViewModel>();
    if (tab == 1) {
      library.openArtist(name);
    } else if (tab == 2) {
      library.openAlbum(name);
    }
    setState(() {
      _collection = CollectionScreen(
        key: ValueKey(++_jump),
        tab: tab,
        initialGenre: tab == 3 ? name : null,
      );

      _selectedIndex = 1;
    });
  }

  double railWidth = 224;
  bool dock = false;
  double dockWidth = 370;
  bool? _extended;
  Future<void> _search() async {
    final track = await showDialog<Track>(
      context: context,
      builder: (_) => TrackSearchDialog(
        playOnSelect: true,
        openCollection: _openCollection,
        openPlaylist: _openPlaylist,
      ),
    );
    if (track == null || !mounted) return;
    final playback = context.read<PlaybackRepository>();
    final queue = playback.queue;
    if (queue.isEmpty) return playback.setQueue([track]);
    final index = queue.indexWhere((item) => item.path == track.path);
    if (index >= 0) return playback.playAtIndex(index);
    await playback.enqueue(track);
    final added = playback.queue.indexWhere((item) => item.path == track.path);
    if (added >= 0) await playback.playAtIndex(added);
  }

  int _selectedIndex = 0;

  bool _isPlayerPanelExpanded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (Platform.isAndroid) {
      _navigation.setMethodCallHandler((call) async {
        if (call.method == 'openPlayer' && mounted) _openPlayer();
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      context.read<PlaybackRepository>().savePlaybackState();
      context.read<ListeningLog>().flush();
    }
  }

  @override
  void dispose() {
    _homeVisits.dispose();
    WidgetsBinding.instance.removeObserver(this);
    if (Platform.isAndroid) _navigation.setMethodCallHandler(null);
    super.dispose();
  }

  void _openPlaylist(int id) => setState(() {
    _playlists = PlaylistsScreen(key: ValueKey(id), selectedPlaylistId: id);
    _selectedIndex = 3;
  });

  void _onItemClicked(int index) {
    if (index == 0 && _selectedIndex != 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _selectedIndex == 0) _homeVisits.value++;
      });
    }
    setState(() {
      if (index == 1) _collection = const CollectionScreen();

      if (index == 3) _playlists = const PlaylistsScreen();
      _selectedIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    context.select<SettingsViewModel?, int>((_) => Option.shortcut.value);
    if (_compact) {
      return ListeningScreen(
        onRestore: _restore,
        pinned: _pinned,
        onPin: () async {
          final pin = !_pinned;
          await _window.invokeMethod<void>('pin', pin);
          if (mounted) setState(() => _pinned = pin);
        },
      );
    }
    final colors = Theme.of(context).colorScheme;
    final width = MediaQuery.sizeOf(context).width;
    final sidebar = Platform.isWindows && width >= 760;
    final expandable = sidebar && width >= 960;
    final extended = expandable && (_extended ?? true);
    final navigation = MusicNavigation(
      selectedIndex: _selectedIndex,
      onItemClicked: _onItemClicked,
      sidebar: sidebar,
      extended: extended,
      width: railWidth,
      openPlaylist: _openPlaylist,
    );
    final preview = _selectedIndex == 5 ? context.read<StudioPreview>() : null;
    final playback = context.read<PlaybackRepository>();
    return CallbackShortcuts(
      bindings: {
        if (Platform.isWindows) ...{
          const PlayPauseShortcut(): () =>
              context.read<PlayerViewModel>().toggleTrackStatus(),
          const SingleActivator(LogicalKeyboardKey.keyF, control: true):
              _search,
          const SingleActivator(LogicalKeyboardKey.keyP, control: true):
              _openPlayer,
          const SingleActivator(LogicalKeyboardKey.arrowRight, control: true):
              playback.nextTrack,
          const SingleActivator(LogicalKeyboardKey.arrowLeft, control: true):
              playback.previousTrack,
          const SingleActivator(LogicalKeyboardKey.keyQ, control: true): () =>
              _onItemClicked(4),
        },
      },
      child: Focus(
        autofocus: Platform.isWindows,
        child: Scaffold(
          appBar: AppBar(
            toolbarHeight: 68,
            flexibleSpace: BrandSurface(preview: preview),
            actionsPadding: const EdgeInsetsDirectional.only(end: 12),
            actions: [
              if (sidebar)
                IconButton(
                  tooltip: 'Keyboard shortcuts',
                  icon: const Icon(Icons.keyboard_outlined),
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Keyboard shortcuts'),
                      content: const Text(
                        'Space    Play/Pause\nCtrl + F    Search\nCtrl + P    Immersive player\nCtrl + Q    Play queue\nCtrl + ←    Previous\nCtrl + →    Next',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('Done'),
                        ),
                      ],
                    ),
                  ),
                ),
              if (sidebar && width >= 1200)
                IconButton(
                  tooltip: 'Dock queue',
                  isSelected: dock,
                  onPressed: () => setState(() => dock = !dock),
                  icon: const Icon(Icons.view_sidebar_outlined),
                ),
              IconButton(
                tooltip: 'Search library',
                icon: const Icon(Icons.search_rounded),
                onPressed: _search,
              ),
              PopupMenuButton<String>(
                tooltip: 'Player and home',
                style: IconButton.styleFrom(
                  backgroundColor: colors.surface,
                  foregroundColor: colors.primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.tune_rounded),
                onSelected: _action,
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: 'listen',
                    child: Row(
                      children: [
                        const Text('Immersive player'),
                        if (sidebar) ...[
                          const Spacer(),
                          Text(
                            'Ctrl + P',
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (Platform.isWindows)
                    const PopupMenuItem(
                      value: 'compact',
                      child: Text('Compact player'),
                    ),
                  const PopupMenuItem(
                    value: 'stats',
                    child: Text('Listening statistics'),
                  ),
                  const PopupMenuItem(
                    value: 'home',
                    child: Text('Customize home'),
                  ),
                ],
              ),
            ],
            leadingWidth: sidebar && !expandable ? 12 : 68,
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
            automaticallyImplyLeading: false,
            leading: sidebar
                ? (expandable
                      ? IconButton(
                          tooltip: extended
                              ? 'Collapse sidebar'
                              : 'Expand sidebar',
                          icon: Icon(
                            extended
                                ? Icons.menu_open_rounded
                                : Icons.menu_rounded,
                          ),
                          onPressed: () =>
                              setState(() => _extended = !extended),
                        )
                      : const SizedBox.shrink())
                : Builder(
                    builder: (context) {
                      return Center(
                        child: IconButton(
                          tooltip: MaterialLocalizations.of(
                            context,
                          ).openAppDrawerTooltip,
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
          bottomNavigationBar: sidebar ? null : navigation,
          body: Provider<OpenCollection>.value(
            value: _openCollection,
            child: Column(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      if (sidebar) navigation,
                      if (extended)
                        MouseRegion(
                          cursor: SystemMouseCursors.resizeColumn,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onHorizontalDragUpdate: (d) => setState(
                              () => railWidth = (railWidth + d.delta.dx).clamp(
                                208,
                                320,
                              ),
                            ),
                            child: const SizedBox(
                              width: 8,
                              child: VerticalDivider(width: 8),
                            ),
                          ),
                        ),
                      Expanded(
                        key: const ValueKey('content'),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            MusicBackground(preview: preview),
                            LazyNavigationStack(
                              index: _selectedIndex,
                              pages: {
                                0: _home,
                                1: _collection,
                                3: _playlists,
                                if (_selectedIndex == 2)
                                  2: const SettingsScreen(),
                                if (_selectedIndex == 4) 4: const QueueScreen(),
                                if (_selectedIndex == 5) 5: const StudioTabs(),
                                if (_selectedIndex == 6)
                                  6: const LibraryTools(),
                                if (_selectedIndex == 7) 7: const ClipsScreen(),
                              },
                            ),
                          ],
                        ),
                      ),
                      if (sidebar && width >= 1200 && _selectedIndex != 4)
                        TweenAnimationBuilder<double>(
                          tween: Tween(end: dock ? 1.0 : 0.0),
                          duration: motionDuration(context, 240),
                          curve: Curves.easeInOutCubic,
                          builder: (context, progress, child) {
                            if (progress == 0) return const SizedBox.shrink();
                            return ClipRect(
                              child: Align(
                                alignment: Alignment.centerLeft,
                                widthFactor: progress,
                                child: child,
                              ),
                            );
                          },
                          child: SizedBox(
                            width: dockWidth.clamp(
                              300.0,
                              width - (extended ? railWidth : 90) - 510,
                            ),
                            child: Row(
                              children: [
                                MouseRegion(
                                  cursor: SystemMouseCursors.resizeColumn,
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onHorizontalDragUpdate: (d) => setState(
                                      () => dockWidth = (dockWidth - d.delta.dx)
                                          .clamp(
                                            300.0,
                                            width -
                                                (extended ? railWidth : 90) -
                                                510,
                                          ),
                                    ),
                                    child: const SizedBox(
                                      width: 10,
                                      child: VerticalDivider(width: 1),
                                    ),
                                  ),
                                ),
                                const Expanded(child: QueueScreen()),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                PlayerScreen(
                  onOpenPlayer: _openPlayer,
                  isExpanded: _isPlayerPanelExpanded,
                  onPlaylistSelected: _openPlaylist,
                  onToggleExpanded: () => setState(() {
                    _isPlayerPanelExpanded = !_isPlayerPanelExpanded;
                  }),
                ),
              ],
            ),
          ),
          drawer: sidebar
              ? null
              : MainDrawer(
                  preview: preview,
                  selectedIndex: _selectedIndex,
                  onItemClicked: _onItemClicked,
                ),
        ),
      ),
    );
  }
}

ThemeData appTheme(Color seed, Brightness brightness) {
  var colors = ColorScheme.fromSeed(
    seedColor: seed,
    brightness: brightness,
    dynamicSchemeVariant: DynamicSchemeVariant.vibrant,
  );
  final surface = switch ((brightness, seed.toARGB32())) {
    (Brightness.dark, 0xffa99bff) => const Color(0xff101116),
    (Brightness.dark, 0xff65c7f7) => const Color(0xff0c151c),
    (Brightness.dark, 0xff70d6a0) => const Color(0xff101814),
    (Brightness.dark, 0xffff91b8) => const Color(0xff1b1218),
    (Brightness.dark, 0xffffad77) => const Color(0xff1b1512),
    (Brightness.light, 0xff6750a4) => const Color(0xfff8f8fc),
    _ => colors.surface,
  };
  colors = colors.copyWith(surface: surface);
  if (brightness == Brightness.dark && Option.amoled.enabled) {
    colors = colors.copyWith(
      surface: Colors.black,
      surfaceContainerLowest: Colors.black,
      surfaceContainerLow: Colors.black,
      surfaceContainer: const Color(0xff101010),
    );
  }
  const cursor = WidgetStateMouseCursor.clickable;
  final motion = ButtonStyle(
    mouseCursor: cursor,
    foregroundBuilder: _pressMotion,
  );
  final hover = windowsClickCursor == null
      ? null
      : colors.primary.withValues(alpha: .11);
  return ThemeData(
    colorScheme: colors,
    visualDensity: VisualDensity(vertical: (Option.density.value - 1) * 1.5),
    brightness: brightness,
    useMaterial3: true,
    textTheme: const TextTheme(
      headlineSmall: TextStyle(fontWeight: FontWeight.w600, letterSpacing: -.5),
      titleLarge: TextStyle(fontWeight: FontWeight.w600, letterSpacing: -.35),
      titleMedium: UiMetrics.songTitle,
      labelLarge: TextStyle(fontWeight: FontWeight.w600, letterSpacing: .1),
    ),

    hoverColor: hover,
    focusColor: colors.primary.withValues(alpha: .20),
    bottomSheetTheme: const BottomSheetThemeData(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(UiMetrics.dialogRadius),
        ),
      ),
    ),
    dividerTheme: DividerThemeData(
      color: colors.outlineVariant.withValues(alpha: .42),
      thickness: 1,
    ),
    listTileTheme: ListTileThemeData(
      mouseCursor: cursor,
      iconColor: colors.primary,
      subtitleTextStyle: TextStyle(
        color: colors.onSurfaceVariant,
        fontSize: 14,
        height: 1.35,
      ),
    ),
    chipTheme: ChipThemeData(
      shape: const StadiumBorder(),
      backgroundColor: colors.surfaceContainerLow,
      selectedColor: colors.primaryContainer,
      checkmarkColor: colors.onPrimaryContainer,
      side: WidgetStateBorderSide.resolveWith(
        (states) => BorderSide(
          color: states.contains(WidgetState.selected)
              ? colors.primary.withValues(alpha: .42)
              : colors.outlineVariant,
        ),
      ),
      labelPadding: const EdgeInsets.symmetric(horizontal: 6),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    sliderTheme: SliderThemeData(
      mouseCursor: cursor,
      trackHeight: 4,
      inactiveTrackColor: colors.surfaceContainerHighest,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(UiMetrics.dialogRadius),
      ),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        ),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(style: motion),
    elevatedButtonTheme: ElevatedButtonThemeData(style: motion),
    menuButtonTheme: MenuButtonThemeData(
      style: ButtonStyle(mouseCursor: cursor),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(mouseCursor: cursor),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      mouseCursor: cursor,
    ),
    checkboxTheme: CheckboxThemeData(mouseCursor: cursor),
    radioTheme: RadioThemeData(mouseCursor: cursor),
    filledButtonTheme: FilledButtonThemeData(style: motion),
    textButtonTheme: TextButtonThemeData(style: motion),
    outlinedButtonTheme: OutlinedButtonThemeData(style: motion),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colors.surfaceContainerHigh,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(width: 2, color: colors.primary),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: colors.outlineVariant),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      mouseCursor: cursor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      color: colors.surfaceContainerLow,
    ),
    switchTheme: SwitchThemeData(mouseCursor: cursor),
    scaffoldBackgroundColor: colors.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: colors.surface.withValues(alpha: .84),
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: colors.onSurface,
        fontSize: 22,
        letterSpacing: -.35,
        fontWeight: FontWeight.w600,
      ),
    ),
    cardTheme: CardThemeData(
      color: colors.surfaceContainerLow,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: .6)),
        borderRadius: BorderRadius.circular(20),
      ),
    ),
    tabBarTheme: TabBarThemeData(
      mouseCursor: cursor,
      dividerColor: Colors.transparent,
      indicatorSize: TabBarIndicatorSize.tab,
      indicator: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      labelColor: colors.onPrimaryContainer,
      unselectedLabelColor: colors.onSurfaceVariant,
      labelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
      unselectedLabelStyle: const TextStyle(
        fontWeight: FontWeight.w600,
        fontSize: 14,
      ),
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
