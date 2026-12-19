import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/models/models.dart';
import 'package:minepro_app/screens/feed_screen.dart';
import 'package:minepro_app/services/api_client.dart';
import 'package:minepro_app/theme/minepro_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeApiClient extends ApiClient {
  @override
  Future<bool> isIntroDismissed() async => false;

  @override
  Future<List<PostItem>> fetchFeed({
    String feed = 'friends',
    String category = '',
    String query = '',
    String author = '',
    int limit = 20,
    int offset = 0,
  }) async {
    return [
      PostItem(
        id: 'post-1',
        author: const PostAuthor(
          id: 'u-2',
          username: 'budi_hse',
          fullName: 'Budi Santoso',
          avatarUrl: '',
          jobTitle: 'HSE Superintendent',
          companyName: 'PT Tambang Jaya',
          siteLocation: 'Pit Sangatta',
          isVerified: true,
        ),
        category: 'safety_k3',
        visibility: 'friends',
        content: 'P2H unit HD785 selesai pagi ini sebelum shift dimulai.',
        mediaUrls: const [],
        locationTag: 'Pit Sangatta',
        likesCount: 4,
        commentsCount: 1,
        isLiked: true,
        isBookmarked: false,
        createdAt: DateTime.now().subtract(const Duration(minutes: 12)),
        updatedAt: DateTime.now().subtract(const Duration(minutes: 12)),
      ),
    ];
  }

  @override
  Future<List<UserProfile>> fetchFriendSuggestions({int limit = 15}) async {
    return const [
      UserProfile(
        id: 'u-3',
        username: 'andi_mekanik',
        fullName: 'Andi Mekanik',
        jobTitle: 'Senior Mechanic',
        siteLocation: 'Workshop A',
      ),
    ];
  }

  @override
  Future<FriendRequestsBundle> fetchFriendRequests() async {
    return const FriendRequestsBundle(incoming: [], outgoing: []);
  }
}

void main() {
  test('MineProThemeController loads and persists theme toggle', () async {
    SharedPreferences.setMockInitialValues({});
    final controller = MineProThemeController();
    await controller.load();
    expect(controller.mode, ThemeMode.light);
    expect(controller.isDark, isFalse);

    await controller.toggle();
    expect(controller.mode, ThemeMode.dark);
    expect(controller.isDark, isTrue);

    final reloaded = MineProThemeController();
    await reloaded.load();
    expect(reloaded.isDark, isTrue);
  });

  testWidgets(
    'FeedScreen super-app layout renders cleanly on 320px width and toggles light/dark theme',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final themeController = MineProThemeController();
      await themeController.load();
      final api = _FakeApiClient();

      await tester.pumpWidget(
        ListenableBuilder(
          listenable: themeController,
          builder: (context, _) => MaterialApp(
            theme: buildMineProLightTheme(),
            darkTheme: buildMineProDarkTheme(),
            themeMode: themeController.mode,
            home: FeedScreen(
              api: api,
              currentUser: const UserProfile(
                id: 'u-1',
                username: 'putu_ops',
                userCode: 'K7M4P',
                fullName: 'Putu Kambium',
                jobTitle: 'Mine Engineer',
                siteLocation: 'Site Kalimantan',
              ),
              themeController: themeController,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('PUTU KAMBIUM'), findsOneWidget);
      expect(find.text('K7M4P'), findsWidgets);
      expect(find.text('MinePro'), findsOneWidget);
      expect(find.text('Safety K3'), findsOneWidget);
      expect(find.text('MinePro Hub  '), findsOneWidget);

      // Toggle from Light to Dark via the hero header icon button while header is visible
      await tester.tap(find.byTooltip('Ubah ke Mode Gelap'));
      await tester.pumpAndSettle();

      expect(themeController.isDark, isTrue);
      expect(find.byTooltip('Ubah ke Mode Terang'), findsOneWidget);

      // Tap user code pill to open QR Code & Barcode dialog
      await tester.tap(find.text('K7M4P').first);
      await tester.pumpAndSettle();

      expect(find.text('QR Code'), findsOneWidget);
      expect(find.text('Barcode'), findsOneWidget);
      expect(find.text('K 7 M 4 P'), findsOneWidget);

      await tester.tap(find.text('Barcode'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tutup'));
      await tester.pumpAndSettle();

      final mineProTopBeforeScroll = tester.getTopLeft(find.text('MinePro')).dy;

      // Scroll through the rest of the feed in Dark Mode at 320px width
      await tester.scrollUntilVisible(
        find.text('P2H unit HD785 selesai pagi ini sebelum shift dimulai.'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.text('P2H unit HD785 selesai pagi ini sebelum shift dimulai.'),
        findsOneWidget,
      );
      // Sticky MinePro card stays fixed at the exact same Y offset after scroll
      expect(
        tester.getTopLeft(find.text('MinePro')).dy,
        equals(mineProTopBeforeScroll),
      );

      // Scroll back up to 'Semua', tap to open AllMenusScreen (max 4 per row), and pick 'Karier'
      await tester.scrollUntilVisible(
        find.text('Semua'),
        -250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Semua'));
      await tester.pumpAndSettle();

      expect(find.text('Semua Menu MinePro'), findsOneWidget);
      expect(find.text('Layanan & Fitur Tambang'), findsOneWidget);
      expect(find.text('Kategori Topik Feed'), findsOneWidget);

      await tester.scrollUntilVisible(find.text('Karier'), 200);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Karier'));
      await tester.pumpAndSettle();

      expect(find.text('Topik aktif: Karier'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
