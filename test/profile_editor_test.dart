import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:vixeo/core/api/api_client.dart';
import 'package:vixeo/core/theme.dart';
import 'package:vixeo/core/widgets/focusable.dart';
import 'package:vixeo/features/auth/auth_repository.dart';
import 'package:vixeo/features/auth/models.dart';
import 'package:vixeo/features/auth/session.dart';
import 'package:vixeo/features/profiles/avatars.dart';
import 'package:vixeo/features/profiles/covers.dart';
import 'package:vixeo/features/profiles/profile_editor_screen.dart';
import 'package:vixeo/features/profiles/profile_image_pickers.dart';

// « Modifier le profil » (developer's request, 30/11/2026, from the video of another app): the
// cover and the avatar at the top, a press on either offers the person's own image or one of the
// list (on its own page); then the fields under their names in small capitals, « Enregistrer » at
// the top right. No « Mes personnages » nor « Sections du profil ».

const _user = User(id: 1, name: 'Davy', email: 'davy@exemple.fr');
final _lea = Profile.fromJson({
  'id': 2,
  'name': 'Léa',
  'username': 'lea',
  'bio': 'Fan de science-fiction.',
  'avatar': 'cat',
  'cover': 'aurore',
});

class _Signed extends SessionController {
  @override
  SessionState build() => SessionState(status: SessionStatus.signedIn, token: 't', user: _user, profile: _lea);
}

class _Auth extends AuthRepository {
  _Auth() : super(ApiClient(token: () => null));

  final updates = <Map<String, Object?>>[];

  @override
  Future<List<Profile>> profiles() async => [_lea];

  @override
  Future<Profile> updateProfile(int profileId, Map<String, Object?> fields) async {
    updates.add(fields);
    return _lea;
  }
}

Finder _pressable(String label) =>
    find.byWidgetPredicate((widget) => widget is VxFocusable && widget.semanticLabel == label);

Future<_Auth> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(430, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final auth = _Auth();
  final router = GoRouter(
    initialLocation: '/profile',
    routes: [
      GoRoute(path: '/profile', builder: (_, _) => const Scaffold(body: Text('Ma page'))),
      GoRoute(path: '/profiles/edit/:id', builder: (_, _) => const ProfileEditorScreen(profileId: 2)),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        sessionProvider.overrideWith(_Signed.new),
        authRepositoryProvider.overrideWithValue(auth),
        avatarCatalogProvider.overrideWith(
          (ref) async => [
            AvatarLicense.fromJson({
              'id': 'vixeo',
              'name': 'Vixeo',
              'avatars': [
                {'id': 'cat', 'name': 'Chat', 'background': '#224433'},
                {'id': 'fox', 'name': 'Renard', 'background': '#AA5500'},
              ],
            }),
          ],
        ),
        coverCatalogProvider.overrideWith(
          (ref) async => [
            CoverStyle.fromJson({
              'id': 'gradients',
              'name': 'Dégradés',
              'covers': [
                {'id': 'aurore', 'name': 'Aurore', 'pattern': 'linear', 'colors': ['#03140A', '#2EE58A']},
                {'id': 'ocean', 'name': 'Océan', 'pattern': 'linear', 'colors': ['#001133', '#3388FF']},
              ],
            }),
          ],
        ),
      ],
      child: MaterialApp.router(theme: buildVixeoTheme(), routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  router.push('/profiles/edit/2');
  await tester.pumpAndSettle();
  return auth;
}

void main() {
  testWidgets('the cover and the avatar on top, the fields under their names, « Enregistrer » at the top right', (
    tester,
  ) async {
    await _pump(tester);

    expect(find.text('Modifier le profil'), findsOneWidget);
    expect(_pressable('Enregistrer'), findsOneWidget);
    expect(_pressable('Changer la couverture'), findsOneWidget);
    expect(_pressable('Changer la photo de profil'), findsOneWidget);
    double top(Finder finder) => tester.getTopLeft(finder).dy;
    // The avatar half over the bottom of the cover.
    final cover = tester.getRect(_pressable('Changer la couverture'));
    final avatar = tester.getRect(_pressable('Changer la photo de profil'));
    expect(avatar.top, lessThan(cover.bottom));
    expect(avatar.bottom, greaterThan(cover.bottom));
    const labels = ['NOM AFFICHÉ', 'IDENTIFIANT', 'BIO', 'RÉSEAUX SOCIAUX'];
    for (var i = 1; i < labels.length; i++) {
      expect(top(find.text(labels[i - 1])), lessThan(top(find.text(labels[i]))), reason: labels[i]);
    }
    // « Compte privé » is in « Paramètres » → « Confidentialité » (01/12/2026).
    for (final gone in [
      'MES PERSONNAGES',
      'SECTIONS DU PROFIL',
      'Choisir un avatar',
      'Photo de profil',
      'Compte privé',
      'CONFIDENTIALITÉ',
    ]) {
      expect(find.text(gone), findsNothing, reason: gone);
    }
    // No big button at the bottom any more.
    expect(find.text('Enregistrer les modifications'), findsNothing);
  });

  testWidgets('a press on the avatar: one of the list, chosen on its page, then saved', (tester) async {
    final auth = await _pump(tester);

    await tester.tap(_pressable('Changer la photo de profil'));
    await tester.pumpAndSettle();
    expect(find.text('Choisir ma propre photo'), findsOneWidget);
    expect(find.text('Choisir dans la liste'), findsOneWidget);
    // No photo yet: nothing to remove.
    expect(find.text('Retirer la photo'), findsNothing);

    await tester.tap(find.text('Choisir dans la liste'));
    await tester.pumpAndSettle();
    expect(find.byType(AvatarPickerScreen), findsOneWidget);
    expect(_pressable('Chat, choisi'), findsOneWidget);
    await tester.tap(_pressable('Renard'));
    await tester.pumpAndSettle();
    expect(find.byType(AvatarPickerScreen), findsNothing);

    await tester.tap(_pressable('Enregistrer'));
    await tester.pumpAndSettle();
    expect(auth.updates.single['avatar'], 'fox');
    expect(find.text('Ma page'), findsOneWidget);
  });

  testWidgets('a press on the cover: one of the list, chosen on its page', (tester) async {
    final auth = await _pump(tester);

    await tester.tap(_pressable('Changer la couverture'));
    await tester.pumpAndSettle();
    expect(find.text('Choisir ma propre image'), findsOneWidget);
    await tester.tap(find.text('Choisir dans la liste'));
    await tester.pumpAndSettle();
    expect(find.byType(CoverPickerScreen), findsOneWidget);
    expect(find.text('DÉGRADÉS'), findsOneWidget);
    expect(_pressable('Couverture Aurore, choisie'), findsOneWidget);
    await tester.tap(_pressable('Couverture Océan'));
    await tester.pumpAndSettle();

    await tester.tap(_pressable('Enregistrer'));
    await tester.pumpAndSettle();
    expect(auth.updates.single['cover'], 'ocean');
  });

  testWidgets('no name: « Enregistrer » can\'t be pressed', (tester) async {
    final auth = await _pump(tester);

    await tester.enterText(find.byType(TextField).first, '');
    await tester.pumpAndSettle();
    await tester.tap(_pressable('Enregistrer'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(auth.updates, isEmpty);
    expect(find.byType(ProfileEditorScreen), findsOneWidget);
  });
}
