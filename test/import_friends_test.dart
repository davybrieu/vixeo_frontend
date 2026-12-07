import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vixeo/core/api/api_client.dart';
import 'package:vixeo/core/theme.dart';
import 'package:vixeo/features/account/import_screen.dart';
import 'package:vixeo/features/account/imports.dart';
import 'package:vixeo/features/auth/models.dart';
import 'package:vixeo/features/auth/session.dart';
import 'package:vixeo/features/catalog/models.dart';
import 'package:vixeo/features/messages/messages.dart';
import 'package:vixeo/features/social/follow_requests_screen.dart';
import 'package:vixeo/features/social/profile_screen.dart';
import 'package:vixeo/features/social/social_repository.dart';

class _Signed extends SessionController {
  @override
  SessionState build() => SessionState(
    status: SessionStatus.signedIn,
    token: 't',
    user: const User(id: 1, name: 'Davy', email: 'davy@exemple.fr'),
    profile: Profile.fromJson({'id': 2, 'name': 'Léa', 'username': 'lea', 'is_private': true}),
  );
}

class _Requests extends SocialRepository {
  _Requests() : super(ApiClient(token: () => null));

  final calls = <String>[];
  final waiting = [const SocialProfile(id: 7, username: 'max', name: 'Max')];

  @override
  Future<List<SocialProfile>> requests() async => [...waiting];

  @override
  Future<void> acceptRequest(String username) async {
    calls.add('accept $username');
    waiting.removeWhere((p) => p.username == username);
  }

  @override
  Future<void> declineRequest(String username) async {
    calls.add('decline $username');
    waiting.removeWhere((p) => p.username == username);
  }
}

Widget _app(Widget home, {List<Override> overrides = const []}) {
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => home),
      GoRoute(path: '/settings/find-friends', builder: (_, _) => const Scaffold(body: Text('Page Retrouver'))),
      GoRoute(path: '/profile/follow-requests', builder: (_, _) => const FollowRequestsScreen()),
      GoRoute(
        path: '/settings/import/:source',
        builder: (_, state) => ImportSourceScreen(source: ImportSource.parse(state.pathParameters['source'])!),
      ),
    ],
  );
  return ProviderScope(
    overrides: [sessionProvider.overrideWith(_Signed.new), ...overrides],
    child: MaterialApp.router(theme: buildVixeoTheme(), routerConfig: router),
  );
}

void main() {
  testWidgets('« Importer mes données »: every app, then how to export from it', (tester) async {
    tester.view.physicalSize = const Size(430, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _app(const ImportScreen(), overrides: [importsProvider.overrideWith((ref) async => const [])]),
    );
    await tester.pumpAndSettle();

    for (final app in ['Letterboxd', 'Trakt', 'TV Time', 'Simkl', 'BetaSeries', 'Refract', 'IMDb', 'Autre appli']) {
      expect(find.text(app), findsOneWidget, reason: app);
    }
    await tester.tap(find.text('Letterboxd'));
    await tester.pumpAndSettle();
    expect(find.text('Exporter depuis Letterboxd'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Étape 2 : Ouvrez « Settings »')), findsOneWidget);
    expect(find.text('Choisir le fichier'), findsOneWidget);
  });

  test('an import as the API gives it', () {
    final item = ProfileImport.fromJson({
      'id': 3,
      'source': 'tvtime',
      'status': 'done',
      'file_name': 'tvtime.zip',
      'counts': {'rows': 40, 'found': 31, 'not_found': 2, 'episodes': 120, 'ratings': 0},
    });
    expect(item.source, ImportSource.tvtime);
    expect(item.isDone, isTrue);
    expect(importSummary(item), '31 titres retrouvés · 120 épisodes · 2 introuvables');
    expect(ImportSource.parse('nope'), isNull);
    for (final source in ImportSource.values) {
      expect(source.steps, isNotEmpty, reason: source.label);
    }
  });

  testWidgets('the state of an import: waiting, done or failed', (tester) async {
    Future<void> show(ProfileImport item) => tester.pumpWidget(
      MaterialApp(theme: buildVixeoTheme(), home: Scaffold(body: ImportStatusCard(item: item))),
    );
    await show(const ProfileImport(id: 1, source: ImportSource.trakt, status: 'running'));
    expect(find.text('Import en cours…'), findsOneWidget);
    await show(const ProfileImport(id: 1, source: ImportSource.trakt, status: 'done', counts: {'found': 1}));
    await tester.pump();
    expect(find.text('Import terminé'), findsOneWidget);
    expect(find.text('1 titre retrouvé'), findsOneWidget);
    await show(const ProfileImport(id: 1, source: ImportSource.trakt, status: 'failed', error: 'Fichier illisible.'));
    expect(find.text('Fichier illisible.'), findsOneWidget);
  });

  testWidgets('my « Abonnements »: « Retrouver mes amis » and « Inviter des amis »', (tester) async {
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _app(
        const SocialCollectionScreen(section: 'following'),
        overrides: [
          socialConnectionsProvider.overrideWith((ref, key) async => const Paged<SocialProfile>(items: [])),
          socialProfileProvider.overrideWith((ref, username) async => const SocialProfile(id: 2, username: 'lea', name: 'Léa')),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Inviter des amis'), findsOneWidget);
    await tester.tap(find.text('Retrouver mes amis'));
    await tester.pumpAndSettle();
    expect(find.text('Page Retrouver'), findsOneWidget);
  });

  testWidgets('my « Abonnés »: « Mes demandes d’abonnement », accepted from their page', (tester) async {
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final social = _Requests();
    await tester.pumpWidget(
      _app(
        const SocialCollectionScreen(section: 'followers'),
        overrides: [
          socialRepositoryProvider.overrideWithValue(social),
          socialConnectionsProvider.overrideWith((ref, key) async => const Paged<SocialProfile>(items: [])),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('Mes demandes d’abonnement, 1 en attente')), findsOneWidget);

    await tester.tap(find.text('Mes demandes d’abonnement'));
    await tester.pumpAndSettle();
    expect(find.text('Max'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Accepter la demande de @max'));
    await tester.pumpAndSettle();
    expect(social.calls, ['accept max']);
    expect(find.text('Aucune demande'), findsOneWidget);
  });

  test('a profile shared in a message', () {
    final card = SharedCard.fromJson({
      'type': 'profile',
      'author': {'id': 7, 'username': 'max', 'name': 'Max', 'bio': 'Cinéphile.', 'photo_url': null},
    });
    expect(card.kind, 'profile');
    expect(card.title, 'Max');
    expect(card.path, '/member/max');
    expect(card.subtitle, 'Profil · @max');
  });
}
