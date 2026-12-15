import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/main.dart';
import 'package:minepro_app/widgets/minepro_logo.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('MineProApp renders branded auth screen when unauthenticated', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(const MineProApp());
    await tester.pumpAndSettle();

    expect(find.text('Mine Pro'), findsOneWidget);
    expect(find.byType(MineProLogo), findsOneWidget);
    expect(find.byType(FilledButton), findsOneWidget);
  });
}
