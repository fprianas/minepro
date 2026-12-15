import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/models/models.dart';
import 'package:minepro_app/screens/bookmarks_screen.dart';
import 'package:minepro_app/screens/explore_screen.dart';
import 'package:minepro_app/screens/feed_screen.dart';
import 'package:minepro_app/screens/profile_screen.dart';
import 'package:minepro_app/services/api_client.dart';

class HomeShell extends StatefulWidget {
  final ApiClient api;
  final UserProfile currentUser;
  final VoidCallback onLogout;
  final void Function(UserProfile updated) onProfileUpdated;

  const HomeShell({
    super.key,
    required this.api,
    required this.currentUser,
    required this.onLogout,
    required this.onProfileUpdated,
  });

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tabIndex = 0;

  @override
  Widget build(BuildContext context) {
    final pages = [
      FeedScreen(
        api: widget.api,
        currentUser: widget.currentUser,
        onOpenExplore: () => setState(() => _tabIndex = 1),
      ),
      ExploreScreen(api: widget.api, currentUser: widget.currentUser),
      BookmarksScreen(api: widget.api, currentUser: widget.currentUser),
      ProfileScreen(
        api: widget.api,
        currentUser: widget.currentUser,
        onLogout: widget.onLogout,
        onProfileUpdated: widget.onProfileUpdated,
      ),
    ];

    return Scaffold(
      body: pages[_tabIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (idx) => setState(() => _tabIndex = idx),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Beranda',
          ),
          NavigationDestination(
            icon: Icon(Icons.group_outlined),
            selectedIcon: Icon(Icons.group_rounded),
            label: 'Teman',
          ),
          NavigationDestination(
            icon: Icon(Icons.bookmark_border_rounded),
            selectedIcon: Icon(Icons.bookmark_rounded),
            label: 'Tersimpan',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            selectedIcon: Icon(Icons.person_rounded),
            label: 'Profil',
          ),
        ],
      ),
    );
  }
}
