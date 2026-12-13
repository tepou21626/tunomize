import 'package:flutter/material.dart';

class MainDrawer extends StatelessWidget {
  final int selectedIndex;
  final void Function(int) onItemClicked;

  const MainDrawer({
    super.key,
    required this.selectedIndex,
    required this.onItemClicked,
  });

  @override
  Widget build(BuildContext context) {
    return Drawer(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          const DrawerHeader(
            decoration: BoxDecoration(color: Colors.blue),
            child: Text('Drawer Header'),
          ),
          ListTile(
            title: const Text('Home'),
            selected: selectedIndex == 0,
            onTap: () {
              onItemClicked(0);
              Navigator.pop(context);
            },
          ),
          ListTile(
            title: const Text('Collection'),
            selected: selectedIndex == 1,
            onTap: () {
              onItemClicked(1);
              Navigator.pop(context);
            },
          ),
          ListTile(
            title: const Text('Settings'),
            selected: selectedIndex == 2,
            onTap: () {
              onItemClicked(2);
              Navigator.pop(context);
            },
          ),
        ],
      ),
    );
  }
}
