import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('MineProApp renders auth screen when unauthenticated', (tester) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(const MineProApp());
    await tester.pumpAndSettle();

    expect(find.text('MinePro'), findsOneWidget);
    expect(find.byType(FilledButton), findsOneWidget);
  });
}
