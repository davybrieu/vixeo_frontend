import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:vixeo/core/api/api_client.dart';
import 'package:vixeo/core/api/api_exception.dart';
import 'package:vixeo/core/theme.dart';
import 'package:vixeo/core/widgets/focusable.dart';
import 'package:vixeo/features/account/phone.dart';
import 'package:vixeo/features/auth/models.dart';
import 'package:vixeo/features/auth/session.dart';
import 'package:vixeo/features/profiles/avatars.dart';
import 'package:vixeo/features/social/find_friends.dart';
import 'package:vixeo/features/social/social_repository.dart';

// « Confidentialité » → « Retrouver mes amis » (01/12/2026): the number verified by SMS, and the
// members among the contacts, found by hashes of their addresses and numbers.

class _Session extends SessionController {
  @override
  SessionState build() => SessionState(
    status: SessionStatus.signedIn,
    token: 't',
    profile: Profile.fromJson({'id': 2, 'name': 'Léa', 'username': 'lea'}),
  );
}

class _Contacts implements ContactsReader {
  _Contacts(this.access);

  ContactsAccess access;
  var asked = 0;

  @override
  Future<ContactsAccess> request() async {
    asked++;
    return access;
  }

  @override
  Future<ContactIdentifiers> read() async =>
      (emails: [' Max@Example.com ', 'pas-une-adresse'], phones: ['06 12 34 56 78', '+33 6 12 34 56 78', '12']);

  @override
  Future<void> openSettings() async {}
}

class _Social extends SocialRepository {
  _Social() : super(ApiClient(token: () => null));

  final sent = <List<String>>[];

  @override
  Future<List<SocialProfile>> matchContacts(List<String> hashes) async {
    sent.add(hashes);
    return [
      SocialProfile.fromJson({'id': 9, 'username': 'max', 'name': 'Max', 'follow_status': 'none'}),
    ];
  }

  @override
  Future<FollowStatus> follow(String username) async => FollowStatus.following;
}

class _Phone extends PhoneRepository {
  _Phone() : super(ApiClient(token: () => null));

  String? code;
  var verified = false;

  @override
  Future<PhoneState> get() async => PhoneState(
    phone: verified ? '+33612345678' : null,
    display: verified ? '+33 6 12 34 56 78' : null,
    available: true,
    countries: const [
      PhoneCountry(code: 'FR', name: 'France', callingCode: '33'),
      PhoneCountry(code: 'BE', name: 'Belgique', callingCode: '32'),
    ],
  );

  @override
  Future<String> sendCode(String phone, String? country) async => '+33 6 12 34 56 78';

  @override
  Future<PhoneState> verify(String code) async {
    if (code != '123456') {
      throw const ApiException('Ce code n’est pas le bon.', fieldErrors: {
        'code': ['Ce code n’est pas le bon.'],
      });
    }
    verified = true;
    return get();
  }
}

String _sha(String value) => sha256.convert(utf8.encode(value)).toString();

Finder _pressable(String label) =>
    find.byWidgetPredicate((widget) => widget is VxFocusable && widget.semanticLabel == label);

Future<_Social> _pump(WidgetTester tester, {required _Contacts contacts, _Phone? phone}) async {
  tester.view.physicalSize = const Size(430, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final social = _Social();
  final router = GoRouter(
    initialLocation: FindFriendsScreen.location,
    routes: [
      GoRoute(path: FindFriendsScreen.location, builder: (_, _) => const FindFriendsScreen()),
      GoRoute(path: PhoneNumberScreen.location, builder: (_, _) => const PhoneNumberScreen()),
      GoRoute(path: '/member/:username', builder: (_, state) => Text('Membre ${state.pathParameters['username']}')),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sessionProvider.overrideWith(_Session.new),
        contactsReaderProvider.overrideWithValue(contacts),
        socialRepositoryProvider.overrideWithValue(social),
        phoneRepositoryProvider.overrideWithValue(phone ?? _Phone()),
        avatarCatalogProvider.overrideWith((ref) async => const <AvatarLicense>[]),
      ],
      child: MaterialApp.router(theme: buildVixeoTheme(), routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return social;
}

void main() {
  test('numbers in E.164, and each address and number hashed once', () {
    expect(normalizePhone('06 12 34 56 78', callingCode: '33'), '+33612345678');
    expect(normalizePhone('+33 (0)6', callingCode: '33'), isNull);
    expect(normalizePhone('0033 6.12.34.56.78', callingCode: '33'), '+33612345678');
    expect(normalizePhone('0470 12 34 56', callingCode: '32'), '+32470123456');
    expect(normalizePhone('12', callingCode: '33'), isNull);
    expect(normalizePhone('abc', callingCode: '33'), isNull);

    final hashes = contactHashes(
      (emails: [' Max@Example.com ', 'max@example.com', 'rien'], phones: ['06 12 34 56 78', '+33612345678']),
      callingCode: '33',
    );
    expect(hashes, [_sha('max@example.com'), _sha('+33612345678')]);
  });

  test('the privacy settings of the profile, on by default', () {
    final before = Profile.fromJson({'id': 1, 'name': 'Léa'});
    expect(before.showInSearchEngines, isTrue);
    expect(before.discoverableByContacts, isTrue);
    // « Qui peut m’écrire »: everyone by default, and for a value this app doesn't know.
    expect(before.messagesFrom, MessagesFrom.everyone);
    expect(Profile.fromJson({'id': 1, 'name': 'Léa', 'messages_from': 'later'}).messagesFrom, MessagesFrom.everyone);
    final after = Profile.fromJson({
      'id': 1,
      'name': 'Léa',
      'show_in_search_engines': false,
      'discoverable_by_contacts': false,
      'messages_from': 'following',
    });
    expect(after.messagesFrom, MessagesFrom.following);
    expect(after.showInSearchEngines, isFalse);
    expect(after.discoverableByContacts, isFalse);
  });

  testWidgets('the members among the contacts, with « Suivre »', (tester) async {
    final contacts = _Contacts(ContactsAccess.granted);
    final social = await _pump(tester, contacts: contacts);

    expect(find.text('VOTRE NUMÉRO'), findsOneWidget);
    expect(_pressable('Ajouter mon numéro'), findsOneWidget);
    await tester.tap(_pressable('Rechercher dans mes contacts'));
    await tester.pumpAndSettle();

    expect(contacts.asked, 1);
    // Only hashes leave the phone.
    expect(social.sent.single, unorderedEquals([_sha('max@example.com'), _sha('+33612345678')]));
    expect(find.text('1 ami sur Vixeo'), findsOneWidget);
    expect(find.text('Max'), findsOneWidget);
    await tester.tap(find.text('Suivre'));
    await tester.pumpAndSettle();
    expect(find.text('Abonné'), findsOneWidget);
  });

  testWidgets('contacts refused for good: the settings of the phone', (tester) async {
    final contacts = _Contacts(ContactsAccess.permanentlyDenied);
    final social = await _pump(tester, contacts: contacts);

    await tester.tap(_pressable('Rechercher dans mes contacts'));
    await tester.pumpAndSettle();
    expect(find.text('Accès aux contacts refusé'), findsOneWidget);
    expect(find.text('Ouvrir les réglages'), findsOneWidget);
    expect(social.sent, isEmpty);
  });

  testWidgets('a number verified by SMS: the code, then back with the number', (tester) async {
    final phone = _Phone();
    await _pump(tester, contacts: _Contacts(ContactsAccess.granted), phone: phone);

    await tester.tap(_pressable('Ajouter mon numéro'));
    await tester.pumpAndSettle();
    expect(find.text('+33'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '06 12 34 56 78');
    await tester.tap(find.text('Recevoir le code'));
    await tester.pumpAndSettle();
    expect(find.textContaining('envoyé au +33 6 12 34 56 78'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '000000');
    await tester.tap(find.text('Vérifier'));
    await tester.pumpAndSettle();
    expect(find.text('Ce code n’est pas le bon.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '123456');
    await tester.tap(find.text('Vérifier'));
    await tester.pumpAndSettle();
    expect(phone.verified, isTrue);
    expect(find.text('+33 6 12 34 56 78'), findsOneWidget);
    expect(_pressable('Retirer le numéro'), findsOneWidget);
  });
}
