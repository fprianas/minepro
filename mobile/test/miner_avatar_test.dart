import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/widgets/minepro_logo.dart';
import 'package:minepro_app/widgets/miner_avatar.dart';

void main() {
  test('MinerAvatarSpec encode and parse round-trip', () {
    const spec = MinerAvatarSpec(
      gender: MinerGender.female,
      helmetColor: Color(0xFF1E88E5),
      vestColor: Color(0xFF84CC16),
    );
    final encoded = spec.encode();
    expect(encoded, 'minepro-avatar:female:1E88E5:84CC16');

    final parsed = MinerAvatarSpec.tryParse(encoded);
    expect(parsed, spec);
  });

  test('MinerAvatarSpec.tryParse rejects invalid inputs', () {
    expect(MinerAvatarSpec.tryParse(''), isNull);
    expect(MinerAvatarSpec.tryParse('https://media.minepro.cloud/a.png'), isNull);
    expect(MinerAvatarSpec.tryParse('minepro-avatar:other:FFFFFF:000000'), isNull);
    expect(MinerAvatarSpec.tryParse('minepro-avatar:male:ZZZZZZ:000000'), isNull);
  });

  testWidgets('MineProAvatar renders MinerAvatarGraphic for avatar spec', (
    tester,
  ) async {
    const spec = MinerAvatarSpec(gender: MinerGender.male);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MineProAvatar(
            fullName: 'Budi Santoso',
            avatarUrl: spec.encode(),
            radius: 28,
          ),
        ),
      ),
    );

    expect(find.byType(MinerAvatarGraphic), findsOneWidget);
  });
}
