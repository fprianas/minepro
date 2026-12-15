import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/models/models.dart';
import 'package:minepro_app/widgets/minepro_logo.dart';
import 'package:minepro_app/widgets/miner_avatar.dart';
import 'package:minepro_app/widgets/post_card.dart';

void main() {
  test('MinerAvatarSpec encode and parse round-trip with hijab, skin, glasses', () {
    const spec = MinerAvatarSpec(
      gender: MinerGender.hijab,
      helmetColor: Color(0xFF1E88E5),
      vestColor: Color(0xFF84CC16),
      skinColor: Color(0xFFB87B54),
      hijabColor: Color(0xFF7F1D1D),
      glasses: MinerGlasses.tinted,
    );
    final encoded = spec.encode();
    expect(
      encoded,
      'minepro-avatar:hijab:1E88E5:84CC16:B87B54:7F1D1D:tinted',
    );

    final parsed = MinerAvatarSpec.tryParse(encoded);
    expect(parsed, spec);
  });

  test('MinerAvatarSpec.tryParse maintains backwards compatibility with 3-part tokens', () {
    final parsed = MinerAvatarSpec.tryParse('minepro-avatar:female:1E88E5:84CC16');
    expect(parsed, isNotNull);
    expect(parsed!.gender, MinerGender.female);
    expect(parsed.helmetColor.toARGB32(), 0xFF1E88E5);
    expect(parsed.vestColor.toARGB32(), 0xFF84CC16);
    expect(parsed.skinColor, MinerAvatarSpec.defaultSkin);
    expect(parsed.glasses, MinerGlasses.none);
  });

  test('MinerAvatarSpec.tryParse rejects invalid inputs', () {
    expect(MinerAvatarSpec.tryParse(''), isNull);
    expect(MinerAvatarSpec.tryParse('https://media.minepro.cloud/a.png'), isNull);
    expect(MinerAvatarSpec.tryParse('minepro-avatar:other:FFFFFF:000000'), isNull);
    expect(MinerAvatarSpec.tryParse('minepro-avatar:male:ZZZZZZ:000000'), isNull);
    expect(
      MinerAvatarSpec.tryParse('minepro-avatar:hijab:FFFFFF:000000:111111:222222:bad'),
      isNull,
    );
  });

  testWidgets('MineProAvatar renders MinerAvatarGraphic for hijab avatar spec', (
    tester,
  ) async {
    const spec = MinerAvatarSpec(
      gender: MinerGender.hijab,
      glasses: MinerGlasses.clear,
      skinColor: Color(0xFF8D5534),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MineProAvatar(
            fullName: 'Siti Aminah',
            avatarUrl: spec.encode(),
            radius: 28,
          ),
        ),
      ),
    );

    expect(find.byType(MinerAvatarGraphic), findsOneWidget);
  });

  testWidgets('PostCard does not overflow on narrow screens with long names', (
    tester,
  ) async {
    final now = DateTime.now();
    final post = PostItem(
      id: 'p1',
      author: const PostAuthor(
        id: 'u1',
        username: 'budi_supervisor_tambang',
        fullName: 'Muhammad Budi Santoso Pratama Wijaya',
        avatarUrl: 'minepro-avatar:male:FAB503:FF6D00',
        jobTitle: 'Senior Mining Safety Superintendent',
        companyName: 'PT Tambang Nusantara',
        siteLocation: 'Site Kalimantan Timur Pit A',
        isVerified: true,
      ),
      category: 'heavy_equipment',
      visibility: 'friends',
      content: 'Pengecekan dump truck sebelum shift pagi.',
      mediaUrls: const [],
      locationTag: 'Pit Alpha Sector Selatan Block 12 Kalimantan Timur',
      likesCount: 3,
      commentsCount: 2,
      isLiked: false,
      isBookmarked: false,
      createdAt: now.subtract(const Duration(minutes: 5)),
      updatedAt: now,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(size: Size(320, 640)),
          child: Scaffold(
            body: Center(
              child: SizedBox(
                width: 300,
                child: PostCard(
                  post: post,
                  currentUserId: 'u1',
                  onTapAuthor: () {},
                  onToggleLike: () {},
                  onToggleBookmark: () {},
                  onOpenComments: () {},
                  onEdit: () {},
                  onDelete: () {},
                ),
              ),
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
  });
}
