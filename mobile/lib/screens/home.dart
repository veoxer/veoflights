import 'package:flutter/material.dart';

import '../main.dart';
import '../strings.dart';
import 'alerts.dart';
import 'search.dart';
import 'settings.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppState.of(context);
    final s = S.of(context);
    return Scaffold(
      // The search form keeps what was typed; the alerts load again each time they are opened.
      body: Stack(children: [
        Offstage(offstage: app.tab != 0, child: TickerMode(enabled: app.tab == 0, child: const SearchScreen())),
        if (app.tab == 1) const AlertsScreen(),
        if (app.tab == 2) const SettingsScreen(),
      ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: app.tab,
        onDestinationSelected: app.showTab,
        destinations: [
          NavigationDestination(icon: const Icon(Icons.search), label: s('search')),
          NavigationDestination(
              icon: const Icon(Icons.notifications_outlined),
              selectedIcon: const Icon(Icons.notifications),
              label: s('alerts')),
          NavigationDestination(
              icon: const Icon(Icons.settings_outlined), selectedIcon: const Icon(Icons.settings), label: s('settings')),
        ],
      ),
    );
  }
}
