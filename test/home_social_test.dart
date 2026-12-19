import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:vixeo/core/local_store.dart';
import 'package:vixeo/core/theme.dart';
import 'package:vixeo/features/auth/models.dart';
import 'package:vixeo/features/auth/session.dart';
import 'package:vixeo/features/catalog/models.dart';
import 'package:vixeo/features/network/home_social.dart';
import 'package:vixeo/features/network/network.dart';
import 'package:vixeo/features/social/social_repository.dart';

// The social part of the home page (developer's request, 11/12/2026): the stories of the accounts
// followed with « Retrouver », and the « Listes en tendance ».

class _Session extends SessionController {
  @override
  SessionState build() => const SessionState(
    status: SessionStatus.signedIn,
    token: 't',
    profile: Profile(id: 2, name: 'Léa', username: 'lea'),
  );
}

const _max = {'id': 7, 'username': 'max', 'name': 'Max', 'avatar': null};
const _zoe = {'id': 9, 'username': 'zoe', 'name': 'Zoé', 'avatar': null};

SocialList _list(int id, String title) => SocialList.fromJson({
  'id': id,
  'author': _max,
  'title': title,
  'items_count': 5,
  'cover': <String>[],
  'likes_count': 12,
  'comments_count': 3,
});

Future<GoRouter> _pump(WidgetTester tester, {List<SocialList>? lists}) async {
  final store = MemoryLocalStore();
  // Max's latest action was already seen with this account (on another device: nothing kept on
  // this one), not Zoé's.
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => Scaffold(
          body: ListView(children: const [HomeStoriesRow(), TrendingListsRow()]),
        ),
      ),
      GoRoute(path: '/settings/find-friends', builder: (_, _) => const Text('Retrouver mes amis')),
      GoRoute(path: TrendingListsRow.location, builder: (_, _) => const Text('Toutes les listes')),
      GoRoute(path: '/lists/:id', builder: (_, state) => Text('Liste ${state.pathParameters['id']}')),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sessionProvider.overrideWith(_Session.new),
        localStoreProvider.overrideWithValue(store),
        homeStoriesProvider.overrideWith(
          (ref) async => [
            (profile: SocialProfile.fromJson(_zoe), latestActivityId: 52, seen: false),
            (profile: SocialProfile.fromJson(_max), latestActivityId: 40, seen: true),
          ],
        ),
        trendingListsProvider.overrideWith(
          (ref, page) async => Paged(
            items: lists ?? [_list(3, 'Mon top 10 de 2026'), _list(4, 'Films de Noël')],
            page: 1,
            totalPages: 1,
            totalResults: lists?.length ?? 2,
          ),
        ),
      ],
      child: MaterialApp.router(theme: buildVixeoTheme(), routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

void main() {
  testWidgets('the stories: « Retrouver » first, then the accounts followed, new ones ringed', (tester) async {
    final router = await _pump(tester);
    expect(find.bySemanticsLabel(RegExp('^Retrouver mes amis')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^Stories de Zoé, nouvelles')), findsOneWidget);
    // Already seen: no ring.
    expect(find.bySemanticsLabel(RegExp(r'^Stories de Max(?!,)')), findsOneWidget);

    await tester.tap(find.text('Retrouver'));
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/settings/find-friends');
  });

  testWidgets('the trending lists: a card each, « Voir tout » and a press opens the list', (tester) async {
    final router = await _pump(tester);
    expect(find.text('Listes en tendance'), findsOneWidget);
    expect(find.text('Mon top 10 de 2026'), findsOneWidget);
    expect(find.text('Films de Noël'), findsOneWidget);

    await tester.tap(find.text('Mon top 10 de 2026'));
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/lists/3');

    router.go('/');
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.chevron_right_rounded));
    await tester.pumpAndSettle();
    expect(router.state.uri.path, TrendingListsRow.location);
  });

  testWidgets('no trending list: no row', (tester) async {
    await _pump(tester, lists: const []);
    expect(find.text('Listes en tendance'), findsNothing);
  });

  test('an action of the « Activité » says whether it was seen as a story, in the account', () {
    final seen = FeedItem.fromJson({
      'kind': 'list',
      'activity_id': 7,
      'story_seen': true,
      'list': {'id': 3, 'author': _max, 'title': 'Top', 'items_count': 4},
    });
    expect(seen?.storySeen, isTrue);
    expect(FeedItem.fromJson({'kind': 'list', 'activity_id': 8, 'list': {'id': 3, 'author': _max, 'title': 'Top'}})?.storySeen, isFalse);
  });

  test('the trending lists read `meta.total` as their count', () {
    final page = Paged.fromJson({
      'data': [
        {'id': 3, 'author': _max, 'title': 'Top', 'items_count': 4},
      ],
      'meta': {'current_page': 1, 'last_page': 3, 'total': 47},
    }, SocialList.fromJson);
    expect(page.totalResults, 47);
    expect(page.totalPages, 3);
  });
}
