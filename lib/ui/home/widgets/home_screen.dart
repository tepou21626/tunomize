import 'package:tunomize/ui/player/widgets/queue_screen.dart';
import 'package:tunomize/ui/core/playback_motion.dart';
import 'home_landing.dart';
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
  final duration = motionDuration(context, down ? 65 : 180);
  return AnimatedScale(
    scale: down ? 0.84 : 1,
    duration: duration,
    curve: Curves.easeOutBack,
    child: AnimatedOpacity(
      opacity: down ? 0.58 : 1,
      duration: duration,
      child: child,
    ),
  );
}

const _iconMotion = IconButtonThemeData(
  style: ButtonStyle(foregroundBuilder: _pressMotion),
);
const _filledMotion = FilledButtonThemeData(
  style: ButtonStyle(foregroundBuilder: _pressMotion),
);

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  // This widget is the root of your application.
  @override
  Widget build(BuildContext context) {
    return Consumer<SettingsViewModel>(
      builder: (context, settings, _) => MaterialApp(
        title: constants.APP_NAME,
        theme: ThemeData(
          iconButtonTheme: _iconMotion,
          filledButtonTheme: _filledMotion,
          // This is the theme of your application.
          //
          // TRY THIS: Try running your application with "flutter run". You'll see
          // the application has a purple toolbar. Then, without quitting the app,
          // try changing the seedColor in the colorScheme below to Colors.green
          // and then invoke "hot reload" (save your changes or press the "hot
          // reload" button in a Flutter-supported IDE, or press "r" if you used
          // the command line to start the app).
          //
          // Notice that the counter didn't reset back to zero; the application
          // state is not lost during the reload. To reset the state, use hot
          // restart instead.
          //
          // This works for code too, not just values: Most code changes can be
          // tested with just a hot reload.
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF7156E8),
            primary: const Color(0xFF6548D8),
            secondary: const Color(0xFF13A89E),
            tertiary: const Color(0xFFFF8A62),
            surface: const Color(0xFFF8F7FC),
          ),
          scaffoldBackgroundColor: const Color(0xFFF8F7FC),
          appBarTheme: const AppBarTheme(
            backgroundColor: Color(0xFFF8F7FC),
            foregroundColor: Color(0xFF28243A),
            elevation: 0,
            centerTitle: false,
            titleTextStyle: TextStyle(
              color: Color(0xFF28243A),
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
          cardTheme: CardThemeData(
            color: Colors.white,
            elevation: 1,
            shadowColor: Color(0x1434266E),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(20)),
            ),
          ),
          tabBarTheme: const TabBarThemeData(
            labelColor: Color(0xFF6548D8),
            unselectedLabelColor: Color(0xFF827F91),
            indicatorSize: TabBarIndicatorSize.label,
            dividerColor: Colors.transparent,
          ),
          sliderTheme: const SliderThemeData(
            activeTrackColor: Color(0xFF7156E8),
            thumbColor: Color(0xFF7156E8),
            inactiveTrackColor: Color(0xFFDCD6F4),
            overlayColor: Color(0x227156E8),
          ),
        ),
        darkTheme: ThemeData(
          iconButtonTheme: _iconMotion,
          filledButtonTheme: _filledMotion,
          useMaterial3: true,
          brightness: Brightness.dark,
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF7156E8),
            brightness: Brightness.dark,
            primary: const Color(0xFFB6A5FF),
            secondary: const Color(0xFF5AD8CB),
            surface: const Color(0xFF171622),
          ),
          scaffoldBackgroundColor: const Color(0xFF111018),
          appBarTheme: const AppBarTheme(
            backgroundColor: Color(0xFF111018),
            foregroundColor: Color(0xFFF4F1FF),
            elevation: 0,
            centerTitle: false,
            titleTextStyle: TextStyle(
              color: Color(0xFFF4F1FF),
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
          cardTheme: CardThemeData(
            color: const Color(0xFF211F2D),
            elevation: 1,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(20)),
            ),
          ),
          tabBarTheme: const TabBarThemeData(
            labelColor: Color(0xFFB6A5FF),
            unselectedLabelColor: Color(0xFFAAA6B8),
            indicatorSize: TabBarIndicatorSize.label,
            dividerColor: Colors.transparent,
          ),
          sliderTheme: const SliderThemeData(
            activeTrackColor: Color(0xFFB6A5FF),
            thumbColor: Color(0xFFB6A5FF),
            inactiveTrackColor: Color(0xFF49445A),
          ),
        ),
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
      if (index == 3) _selectedPlaylistId = null;
      _selectedIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: InkWell(
          onTap: () => _onItemClicked(0),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(widget.title),
          ),
        ),
        leading: Builder(
          builder: (context) {
            return IconButton(
              icon: const Icon(Icons.menu),
              onPressed: () {
                Scaffold.of(context).openDrawer();
              },
            );
          },
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: AnimatedSwitcher(
              duration: motionDuration(context),
              switchInCurve: Curves.easeOut,
              child: switch (_selectedIndex) {
                4 => const QueueScreen(),
                1 => const CollectionScreen(),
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
      drawer: MainDrawer(
        selectedIndex: _selectedIndex,
        onItemClicked: _onItemClicked,
      ),
    );
  }
}
