import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/models/models.dart';
import 'package:minepro_app/screens/auth_screen.dart';
import 'package:minepro_app/screens/home_shell.dart';
import 'package:minepro_app/services/api_client.dart';
import 'package:minepro_app/theme/minepro_theme.dart';
import 'package:minepro_app/widgets/minepro_logo.dart';

void main() {
  runApp(const MineProApp());
}

class MineProApp extends StatefulWidget {
  const MineProApp({super.key});

  @override
  State<MineProApp> createState() => _MineProAppState();
}

class _MineProAppState extends State<MineProApp> {
  final ApiClient _api = ApiClient();
  UserProfile? _currentUser;
  bool _initializing = true;

  @override
  void initState() {
    super.initState();
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    await _api.loadToken();
    if (_api.isAuthenticated) {
      try {
        final user = await _api.fetchMe();
        if (mounted) {
          setState(() {
            _currentUser = user;
            _initializing = false;
          });
        }
        return;
      } catch (_) {
        await _api.clearToken();
      }
    }
    if (mounted) {
      setState(() => _initializing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Mine Pro',
      debugShowCheckedModeBanner: false,
      theme: buildMineProTheme(),
      home: _initializing
          ? const Scaffold(
              body: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    MineProLogo(size: 72),
                    SizedBox(height: 16),
                    CircularProgressIndicator(),
                  ],
                ),
              ),
            )
          : _currentUser == null
              ? AuthScreen(
                  api: _api,
                  onAuthenticated: (user) => setState(() => _currentUser = user),
                )
              : HomeShell(
                  api: _api,
                  currentUser: _currentUser!,
                  onProfileUpdated: (updated) =>
                      setState(() => _currentUser = updated),
                  onLogout: () async {
                    await _api.clearToken();
                    if (mounted) {
                      setState(() => _currentUser = null);
                    }
                  },
                ),
    );
  }
}
