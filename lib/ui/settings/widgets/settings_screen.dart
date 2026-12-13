import 'package:flutter/material.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Settings'),
          bottom: const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.settings_rounded), text: 'General'),
              Tab(icon: Icon(Icons.palette_rounded), text: 'Appearance'),
              Tab(icon: Icon(Icons.info_rounded), text: 'About'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            const _SettingsPlaceholder(
              icon: Icons.speaker_rounded,
              title: 'Sound your way',
              subtitle: 'Playback options will live here.',
            ),
            const _SettingsPlaceholder(
              icon: Icons.color_lens_rounded,
              title: 'A little more you',
              subtitle: 'Choose the look that feels right.',
            ),
            const _SettingsPlaceholder(
              icon: Icons.favorite_rounded,
              title: 'Made for music lovers',
              subtitle: 'Thanks for listening with Tunomize.',
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsPlaceholder extends StatelessWidget {
  const _SettingsPlaceholder({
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
            width: 84,
            height: 84,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: const LinearGradient(
                colors: [Color(0xFFECE7FF), Color(0xFFDDF8F3)],
              ),
            ),
            child: Icon(icon, size: 38, color: Theme.of(context).colorScheme.primary),
          ),
          const SizedBox(height: 18),
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(subtitle, textAlign: TextAlign.center),
        ],
      ),
    ),
  );
}
