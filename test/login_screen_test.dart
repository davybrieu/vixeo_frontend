import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vixeo/core/widgets/common.dart' show VxLogo;
import 'package:vixeo/core/api/api_client.dart';
import 'package:vixeo/core/api/session_storage.dart';
import 'package:vixeo/core/theme.dart';
import 'package:vixeo/features/auth/auth_repository.dart';
import 'package:vixeo/features/auth/login_screen.dart';
import 'package:vixeo/features/auth/models.dart';
import 'package:vixeo/features/auth/session.dart';
import 'package:vixeo/features/auth/social_sign_in.dart';
import 'package:vixeo/features/auth/poster_wall.dart';

class FakeAuthRepository extends AuthRepository {
  FakeAuthRepository() : super(ApiClient(token: () => null));
  String? requestedEmail;
  String? verifiedEmail;
  String? verifiedCode;

  @override
  Future<String> requestEmailCode({required String email}) async {
    requestedEmail = email;
    return 'Un code vient de vous être envoyé.';
  }

  @override
  Future<({String? token, User? user, bool created, String? registrationTicket})> verifyEmailCode({
    required String email,
    required String code,
  }) async {
    verifiedEmail = email;
    verifiedCode = code;
    return (
      token: 'token-email',
      user: const User(
        id: 1,
        name: 'Davy',
        email: 'davy@exemple.fr',
        profile: Profile(id: 1, name: 'Davy', username: 'davy'),
      ),
      created: false,
      registrationTicket: null,
    );
  }

  @override
  Future<List<Profile>> profiles() async => const [];

  @override
  Future<Map<String, bool>> socialProviders() async => {'google': true, 'apple': false};

  @override
  Future<({String? token, User? user, bool created, String? registrationTicket})> socialToken({required String code, required String verifier}) async =>
      (token: 'token-social', user: const User(id: 2, name: 'Léa', email: 'lea@gmail.com'), created: false, registrationTicket: null);
}

class SignedOut extends SessionController {
  @override
  SessionState build() => const SessionState(status: SessionStatus.signedOut);
}

class FakeBrowser implements BrowserAuthorizer {
  FakeBrowser(this.back);
  Uri? back;
  Uri? opened;

  @override
  Future<Uri> prepare() async => Uri.parse(appRedirect);
  @override
  Future<Uri?> authorize(Uri url) async { opened = url; return back; }
  @override
  void cancel() {}
}

void main() {
  late FakeAuthRepository auth;
  late MemorySessionStorage storage;
  late ProviderContainer container;
  late FakeBrowser browser;

  setUp(() {
    auth = FakeAuthRepository();
    storage = MemorySessionStorage();
    browser = FakeBrowser(Uri.parse('app.vixeo://auth?code=email-code'));
    container = ProviderContainer(overrides: [
      authRepositoryProvider.overrideWithValue(auth),
      sessionStorageProvider.overrideWithValue(storage),
      browserAuthorizerProvider.overrideWithValue(browser),
      sessionProvider.overrideWith(SignedOut.new),
      // The wall of posters: none here (no network in the tests).
      welcomePostersProvider.overrideWith((ref) async => const []),
    ]);
  });

  tearDown(() => container.dispose());

  Future<void> pumpPage(WidgetTester tester, Widget page) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(theme: buildVixeoTheme(), home: page),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('welcome page offers social sign-in and email sign-in', (tester) async {
    await pumpPage(tester, const LoginScreen());
    expect(find.text('Continuer avec Google'), findsOneWidget);
    expect(find.text('Continuer avec Apple'), findsOneWidget);
    expect(find.text('Continuer avec l’e-mail'), findsOneWidget);
    // Developer's request, 16/12/2026: the tagline's first line only, no « Connexion » title, no
    // sentence about Google and Apple at the bottom; the logo centered, the tagline on the left.
    expect(find.text('Regardez vos films et vos séries'), findsOneWidget);
    expect(find.textContaining('Partagez vos avis'), findsNothing);
    expect(find.text('Connexion'), findsNothing);
    expect(find.textContaining('ne reçoit de Google'), findsNothing);
    final logo = tester.getCenter(find.byType(VxLogo));
    expect(logo.dx, closeTo(390 / 2, 1));
    final tagline = tester.getTopLeft(find.text('Regardez vos films et vos séries'));
    final email = tester.getTopLeft(find.text('Continuer avec l’e-mail').hitTestable());
    expect(tagline.dx, lessThan(email.dx));
    // Smaller buttons (48 high on a phone).
    final google = find.ancestor(of: find.text('Continuer avec Google'), matching: find.byType(Container)).first;
    expect(tester.getSize(google).height, 48);
  });

  testWidgets('email sign-in sends and verifies a six-digit code without opening a browser', (tester) async {
    await pumpPage(tester, const EmailLoginScreen());
    expect(find.byType(TextFormField), findsOneWidget);
    expect(find.textContaining('code à 6 chiffres valable 10 minutes'), findsOneWidget);
    expect(find.text('Mot de passe oublié ?'), findsNothing);
    expect(find.text('Mot de passe'), findsNothing);

    await tester.enterText(find.byType(TextFormField), '  davy@exemple.fr ');
    await tester.tap(find.text('Recevoir mon code'));
    await tester.pumpAndSettle();

    expect(auth.requestedEmail, 'davy@exemple.fr');
    expect(browser.opened, isNull);
    // The field's name above it, in small capitals, like every field (16/12/2026).
    expect(find.text('CODE DE VÉRIFICATION'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).last, '123456');
    await tester.tap(find.text('Valider et me connecter'));
    await tester.pumpAndSettle();

    expect(auth.verifiedEmail, 'davy@exemple.fr');
    expect(auth.verifiedCode, '123456');
    expect(container.read(sessionProvider).isSignedIn, isTrue);
    expect(storage.token, 'token-email');
  });

  testWidgets('invalid email is rejected before sending a link', (tester) async {
    await pumpPage(tester, const EmailLoginScreen());
    await tester.enterText(find.byType(TextFormField), 'not-an-email');
    await tester.tap(find.text('Recevoir mon code'));
    await tester.pumpAndSettle();

    expect(find.text('Adresse e-mail invalide.'), findsOneWidget);
    expect(auth.requestedEmail, isNull);
  });
}
