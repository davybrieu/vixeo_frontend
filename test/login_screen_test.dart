import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vixeo/core/widgets/common.dart' show VxLogo;
import 'package:vixeo/core/api/api_client.dart';
import 'package:vixeo/core/api/session_storage.dart';
import 'package:vixeo/core/device/layout.dart';
import 'package:vixeo/core/local_store.dart';
import 'package:vixeo/core/theme.dart';
import 'package:vixeo/features/auth/auth_repository.dart';
import 'package:vixeo/features/auth/email_link.dart';
import 'package:vixeo/features/auth/intro_screen.dart';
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
  String? linkEmail;
  String? linkChallenge;
  String? linkToken;
  String? linkVerifier;

  @override
  Future<void> requestEmailLink({required String email, required String challenge, String? redirectUri}) async {
    linkEmail = email;
    linkChallenge = challenge;
  }

  @override
  Future<({String? token, User? user, bool created, String? registrationTicket})> verifyEmailLink({
    required String token,
    required String verifier,
  }) async {
    linkToken = token;
    linkVerifier = verifier;
    return (
      token: 'token-link',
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

  // The TV's card of the sign-in page asks for a code to show.
  @override
  Future<DeviceCode> startDeviceLogin() async => DeviceCode(
    deviceCode: 'secret',
    userCode: 'K7F29Q',
    expiresIn: const Duration(minutes: 10),
    interval: const Duration(seconds: 5),
  );

  @override
  Future<({String token, User user})?> pollDeviceLogin(String deviceCode) async => null;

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
  late MemoryLocalStore store;

  setUp(() {
    auth = FakeAuthRepository();
    store = MemoryLocalStore()..values[IntroSeen.key] = '1';
    storage = MemorySessionStorage();
    browser = FakeBrowser(Uri.parse('app.vixeo://auth?code=email-code'));
    container = ProviderContainer(overrides: [
      authRepositoryProvider.overrideWithValue(auth),
      sessionStorageProvider.overrideWithValue(storage),
      browserAuthorizerProvider.overrideWithValue(browser),
      localStoreProvider.overrideWithValue(store),
      emailLinkWaiterProvider.overrideWithValue(null),
      sessionProvider.overrideWith(SignedOut.new),
      // The wall of posters: none here (no network in the tests).
      welcomePostersProvider.overrideWith((ref) async => const []),
    ]);
  });

  tearDown(() => container.dispose());

  Future<void> pumpPage(
    WidgetTester tester,
    Widget page, {
    Size size = const Size(390, 844),
    bool settle = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(theme: buildVixeoTheme(), home: page),
    ));
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      // The app's loading breathes forever: a few frames instead.
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }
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

  testWidgets('the e-mail form opens under its button, then sends a link (no page, no code)', (tester) async {
    await pumpPage(tester, const LoginScreen());
    expect(find.byType(TextField), findsNothing);

    await tester.tap(find.text('Continuer avec l’e-mail'));
    await tester.pumpAndSettle();
    // Right under the button, the field's name above it like every field.
    expect(find.text('ADRESSE E-MAIL'), findsOneWidget);
    expect(
      tester.getTopLeft(find.byType(TextField)).dy,
      greaterThan(tester.getBottomLeft(find.text('Continuer avec l’e-mail')).dy),
    );

    await tester.enterText(find.byType(TextField), '  davy@exemple.fr ');
    await tester.tap(find.text('Recevoir le lien'));
    await tester.pumpAndSettle();

    expect(auth.linkEmail, 'davy@exemple.fr');
    expect(auth.requestedEmail, isNull);
    expect(browser.opened, isNull);
    // The secret stays on the device; only its S256 challenge was sent.
    final verifier = store.values[emailLinkVerifierKey];
    expect(verifier, isNotNull);
    expect(auth.linkChallenge, pkceChallenge(verifier!));
    expect(find.textContaining('Lien envoyé à davy@exemple.fr'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Renvoyer le lien'), findsOneWidget);

    await tester.tap(find.text('Modifier l’adresse'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('invalid email is rejected before sending a link', (tester) async {
    await pumpPage(tester, const LoginScreen());
    await tester.tap(find.text('Continuer avec l’e-mail'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'not-an-email');
    await tester.tap(find.text('Recevoir le lien'));
    await tester.pumpAndSettle();

    expect(find.text('Adresse e-mail invalide.'), findsOneWidget);
    expect(auth.linkEmail, isNull);
  });

  testWidgets('the link signs in on the device that asked for it', (tester) async {
    store.values[emailLinkVerifierKey] = 'secret-of-this-device';
    await pumpPage(tester, const EmailLinkScreen(token: 'link-token'), settle: false);

    expect(auth.linkToken, 'link-token');
    expect(auth.linkVerifier, 'secret-of-this-device');
    expect(container.read(sessionProvider).isSignedIn, isTrue);
    expect(storage.token, 'token-link');
    expect(store.values[emailLinkVerifierKey], isNull);
  });

  testWidgets('the link opened on another device says where to open it', (tester) async {
    await pumpPage(tester, const EmailLinkScreen(token: 'link-token'), settle: false);

    expect(find.text('Connexion impossible'), findsOneWidget);
    expect(find.text(otherDeviceMessage), findsOneWidget);
    expect(auth.linkToken, isNull);
    expect(container.read(sessionProvider).isSignedIn, isFalse);
  });

  testWidgets('a TV gets a six-digit code instead of a link, typed on the same page', (tester) async {
    DeviceInfo.isTv = true;
    addTearDown(() => DeviceInfo.isTv = false);
    container.dispose();
    container = ProviderContainer(overrides: [
      authRepositoryProvider.overrideWithValue(auth),
      sessionStorageProvider.overrideWithValue(storage),
      browserAuthorizerProvider.overrideWithValue(null),
      localStoreProvider.overrideWithValue(store),
      emailLinkWaiterProvider.overrideWithValue(null),
      sessionProvider.overrideWith(SignedOut.new),
      welcomePostersProvider.overrideWith((ref) async => const []),
    ]);
    await pumpPage(tester, const LoginScreen(), size: const Size(1600, 1600));
    expect(find.text('Continuer avec Google'), findsNothing);
    await tester.tap(find.text('Continuer avec l’e-mail'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'davy@exemple.fr');
    await tester.tap(find.text('Recevoir un code'));
    await tester.pumpAndSettle();

    expect(auth.requestedEmail, 'davy@exemple.fr');
    expect(auth.linkEmail, isNull);
    expect(find.text('CODE REÇU PAR E-MAIL'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '123456');
    await tester.tap(find.text('Valider'));
    await tester.pumpAndSettle();

    expect(auth.verifiedCode, '123456');
    expect(container.read(sessionProvider).isSignedIn, isTrue);
    expect(storage.token, 'token-email');
  });
}
