import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/screens/auth_screen.dart';
import 'package:minepro_app/services/api_client.dart';

void main() {
  testWidgets('AuthScreen navigates to Reset Password from Lupa Password link', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AuthScreen(
          api: ApiClient(),
          onAuthenticated: (_) {},
        ),
      ),
    );

    expect(find.text('Lupa Password?'), findsOneWidget);

    await tester.tap(find.text('Lupa Password?'));
    await tester.pumpAndSettle();

    expect(find.text('Reset Password'), findsOneWidget);
    expect(find.text('Email Terdaftar'), findsOneWidget);
    expect(find.text('Kirim Kode OTP Reset'), findsOneWidget);
  });

  testWidgets('AuthScreen shows clear error on invalid register input', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AuthScreen(
          api: ApiClient(),
          onAuthenticated: (_) {},
        ),
      ),
    );

    await tester.tap(find.text('Daftar Akun'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Daftar & Kirim OTP'));
    await tester.tap(find.text('Daftar & Kirim OTP'));
    await tester.pump();

    expect(find.text('Nama lengkap wajib diisi.'), findsOneWidget);
  });
}
