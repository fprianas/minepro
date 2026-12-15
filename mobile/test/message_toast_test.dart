import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/widgets/minepro_message_toast.dart';

void main() {
  testWidgets(
    'MineProMessageToastController displays custom banner and auto-dismisses within 5s',
    (tester) async {
      final controller = MineProMessageToastController();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => Center(
                child: ElevatedButton(
                  onPressed: () {
                    controller.show(
                      context: ctx,
                      senderName: 'Budi Tambang',
                      senderAvatarUrl: '',
                      previewText: 'Unit DT-12 siap operasi di Pit A',
                      subtitleTag: 'Pit A · KPC',
                      duration: const Duration(seconds: 5),
                    );
                  },
                  child: const Text('Show'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Show'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('PESAN MASUK'), findsOneWidget);
      expect(find.text('Budi Tambang'), findsOneWidget);
      expect(find.text('Unit DT-12 siap operasi di Pit A'), findsOneWidget);

      // Advance past the 5-second countdown + exit animation.
      await tester.pump(const Duration(seconds: 5));
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Budi Tambang'), findsNothing);
      controller.dispose();
    },
  );
}
