import 'package:fitcoach/features/auth/auth_controller.dart';
import 'package:fitcoach/features/auth/login_page.dart';
import 'package:fitcoach/router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('redirecionamento conforme a sessão', () {
    const loading = AuthState.loading();
    const out = AuthState.signedOut();
    const fresh = AuthState(status: AuthStatus.signedIn);
    const ready = AuthState(status: AuthStatus.signedIn, onboarded: true);

    expect(redirectFor(loading, '/'), '/splash');
    expect(redirectFor(out, '/workouts'), '/login');
    expect(redirectFor(out, '/register'), isNull);
    expect(redirectFor(fresh, '/'), '/onboarding');
    expect(redirectFor(fresh, '/onboarding'), isNull);
    expect(redirectFor(ready, '/login'), '/');
    expect(redirectFor(ready, '/workouts'), isNull);
  });

  testWidgets('o login valida os campos antes de enviar', (tester) async {
    await tester.pumpWidget(ProviderScope(child: const MaterialApp(home: LoginPage())));

    await tester.tap(find.text('Entrar'));
    await tester.pump();

    expect(find.text('Informe um e-mail válido.'), findsOneWidget);
    expect(find.text('Informe a senha.'), findsOneWidget);
  });
}
