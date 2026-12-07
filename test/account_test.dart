import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:vixeo/core/api/api_client.dart';
import 'package:vixeo/core/api/session_storage.dart';
import 'package:vixeo/core/theme.dart';
import 'package:vixeo/features/account/account_screen.dart';
import 'package:vixeo/features/account/import_screen.dart';
import 'package:vixeo/features/auth/auth_repository.dart';
import 'package:vixeo/features/auth/models.dart';
import 'package:vixeo/features/auth/session.dart';
import 'package:vixeo/features/auth/social_sign_in.dart';

const davy = User(id: 1, name: 'Davy', email: 'davy@exemple.fr');

class FakeAccountAuth extends AuthRepository {
  FakeAccountAuth() : super(ApiClient(token: () => null));
  final calls = <String>[];

  @override
  Future<String> updateEmail({required String email, required String redirectUri, required String challenge}) async {
    calls.add('email $email');
    return 'Un lien de confirmation a été envoyé.';
  }

  @override
  Future<({String token, User user})> emailToken({required String code, required String verifier}) async {
    calls.add('redeem $code');
    return (token: 'new-token', user: User(id: davy.id, name: davy.name, email: 'nouveau@exemple.fr'));
  }

  @override
  Future<void> deleteAccount() async => calls.add('delete');

  @override
  Future<String> exportData() async {
    calls.add('export');
    return 'Vos données ont été envoyées à davy@exemple.fr.';
  }
}

class FakeBrowser implements BrowserAuthorizer {
  @override
  Future<Uri> prepare() async => Uri.parse('app.vixeo://auth');
  @override
  Future<Uri?> authorize(Uri url) async => Uri.parse('app.vixeo://auth?code=change-code');
  @override
  void cancel() {}
}

class SignedIn extends SessionController {
  @override
  SessionState build() => const SessionState(status: SessionStatus.signedIn, token: 't', user: davy);
}

(ProviderContainer, FakeAccountAuth, MemorySessionStorage) setUpContainer() {
  final auth = FakeAccountAuth();
  final storage = MemorySessionStorage()..token = 't';
  final container = ProviderContainer(overrides: [
    authRepositoryProvider.overrideWithValue(auth),
    sessionStorageProvider.overrideWithValue(storage),
    sessionProvider.overrideWith(SignedIn.new),
    browserAuthorizerProvider.overrideWithValue(FakeBrowser()),
  ]);
  addTearDown(container.dispose);
  return (container, auth, storage);
}

Widget app(ProviderContainer container, Widget child) => UncontrolledProviderScope(
  container: container,
  child: MaterialApp(theme: buildVixeoTheme(), home: child),
);

/// « Mon compte » and the pages it opens (a page each, no window: developer's request, 30/11/2026).
Widget accountApp(ProviderContainer container) {
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const AccountScreen()),
      GoRoute(path: ChangeEmailScreen.location, builder: (_, _) => const ChangeEmailScreen()),
      GoRoute(path: DeleteAccountScreen.location, builder: (_, _) => const DeleteAccountScreen()),
    ],
  );
  addTearDown(router.dispose);
  return UncontrolledProviderScope(
    container: container,
    child: MaterialApp.router(theme: buildVixeoTheme(), routerConfig: router),
  );
}

void main() {
  testWidgets('changes the sign-in email on its own page, without a password', (tester) async {
    final (container, auth, _) = setUpContainer();
    await tester.pumpWidget(accountApp(container));

    await tester.tap(find.text('Modifier l’adresse e-mail'));
    await tester.pumpAndSettle();
    // A page, not a window.
    expect(find.byType(Dialog), findsNothing);
    expect(find.byType(ChangeEmailScreen), findsOneWidget);
    expect(find.text('Mot de passe'), findsNothing);
    await tester.enterText(find.byType(TextField), 'nouveau@exemple.fr');
    await tester.tap(find.text('Envoyer le lien de confirmation'));
    await tester.pumpAndSettle();

    expect(auth.calls, ['email nouveau@exemple.fr', 'redeem change-code']);
    expect(container.read(sessionProvider).user?.email, 'nouveau@exemple.fr');
    expect(container.read(sessionProvider).token, 'new-token');
    // Back on « Mon compte ».
    expect(find.byType(ChangeEmailScreen), findsNothing);
    expect(find.text('Votre nouvelle adresse e-mail a été confirmée.'), findsOneWidget);
  });

  testWidgets('a wrong address stays on the page', (tester) async {
    final (container, auth, _) = setUpContainer();
    await tester.pumpWidget(accountApp(container));
    await tester.tap(find.text('Modifier l’adresse e-mail'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'nouveau');
    await tester.tap(find.text('Envoyer le lien de confirmation'));
    await tester.pumpAndSettle();
    expect(find.text('Adresse e-mail invalide.'), findsOneWidget);
    expect(auth.calls, isEmpty);
  });

  testWidgets('deletes the account from its own page, without a password', (tester) async {
    final (container, auth, _) = setUpContainer();
    await tester.pumpWidget(accountApp(container));

    await tester.ensureVisible(find.text('Supprimer mon compte'));
    await tester.tap(find.text('Supprimer mon compte'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(find.byType(DeleteAccountScreen), findsOneWidget);
    expect(find.text('Mot de passe'), findsNothing);
    expect(find.byType(TextField), findsNothing);
    expect(auth.calls, isEmpty);

    await tester.ensureVisible(find.text('Supprimer définitivement'));
    await tester.tap(find.text('Supprimer définitivement'));
    await tester.pumpAndSettle();
    expect(auth.calls, ['delete']);
    expect(container.read(sessionProvider).status, SessionStatus.signedOut);
  });

  testWidgets('« Exporter mes données »: its own page of « Paramètres », the data sent by email', (tester) async {
    final (container, auth, _) = setUpContainer();
    await tester.pumpWidget(app(container, const AccountScreen()));
    // No longer on « Mon compte ».
    expect(find.text('Recevoir mes données'), findsNothing);

    await tester.pumpWidget(app(container, const ExportScreen()));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Recevoir mes données'));
    await tester.tap(find.text('Recevoir mes données'));
    await tester.pumpAndSettle();

    expect(auth.calls, ['export']);
    expect(find.text('Vos données ont été envoyées à davy@exemple.fr.'), findsOneWidget);
  });
}
