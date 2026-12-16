import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:vixeo/core/share.dart';
import 'package:vixeo/router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:vixeo/core/api/api_client.dart';
import 'package:vixeo/core/theme.dart';
import 'package:vixeo/core/widgets/focusable.dart';
import 'package:vixeo/core/widgets/page_header.dart';
import 'package:vixeo/features/auth/auth_repository.dart';
import 'package:vixeo/features/auth/models.dart';
import 'package:vixeo/features/auth/session.dart';
import 'package:vixeo/features/catalog/catalog_repository.dart';
import 'package:vixeo/features/catalog/models.dart';
import 'package:vixeo/features/catalog/widgets.dart';
import 'package:vixeo/features/library/library.dart';
import 'package:vixeo/features/library/my_list_screen.dart';
import 'package:vixeo/core/local_store.dart';
import 'package:vixeo/features/network/activity_story.dart';
import 'package:vixeo/features/network/network.dart';
import 'package:vixeo/features/network/title_comments.dart';
import 'package:vixeo/features/notifications/inbox.dart';
import 'package:vixeo/features/profiles/avatars.dart';
import 'package:vixeo/features/profiles/message_settings_screen.dart';
import 'package:vixeo/features/profiles/privacy_settings_screen.dart';
import 'package:vixeo/features/profiles/profile_settings_screen.dart';
import 'package:vixeo/features/social/profile_screen.dart';
import 'package:vixeo/features/social/profile_statistics.dart';
import 'package:vixeo/features/social/profile_view.dart';
import 'package:vixeo/features/social/review_likes.dart';
import 'package:vixeo/features/social/social_links.dart';
import 'package:vixeo/features/social/social_repository.dart';
import 'package:vixeo/features/tmdb/tmdb.dart';
import 'package:vixeo/features/updates/updates.dart' show InstalledVersion, appVersionProvider;

const _user = User(id: 1, name: 'Davy', email: 'davy@exemple.fr');

class _Signed extends SessionController {
  @override
  SessionState build() => SessionState(
    status: SessionStatus.signedIn,
    token: 't',
    user: _user,
    profile: Profile.fromJson({'id': 2, 'name': 'Léa', 'username': 'lea', 'bio': 'Fan de science-fiction.'}),
  );
}

/// Records the saved profile fields instead of talking to the API.
class _SavingAuth extends AuthRepository {
  _SavingAuth() : super(ApiClient(token: () => null));

  final updates = <Map<String, Object?>>[];

  @override
  Future<Profile> updateProfile(int profileId, Map<String, Object?> fields) async {
    updates.add(fields);
    return Profile.fromJson({'id': profileId, 'name': 'Léa', 'username': 'lea', ...fields});
  }
}

class _Library extends LibraryController {
  @override
  Future<LibraryState> build() async => LibraryState({
    'tmdb|movie:438631': ProfileItem(
      source: 'tmdb',
      itemId: 'movie:438631',
      type: 'movie',
      title: 'Dune',
      year: 2021,
      isFavorite: true,
      favoritedAt: DateTime(2026, 11, 10),
    ),
    'tmdb|tv:1399': ProfileItem(
      source: 'tmdb',
      itemId: 'tv:1399',
      type: 'tv',
      title: 'Les Hautes Terres',
      year: 2011,
      isFavorite: true,
      favoritedAt: DateTime(2026, 11, 12),
    ),
    // Watched only: not « À voir ».
    'tmdb|movie:550': ProfileItem(
      source: 'tmdb',
      itemId: 'movie:550',
      type: 'movie',
      title: 'Fight Club',
      isWatched: true,
      watchedAt: DateTime(2026, 11, 11),
    ),
    // In « J'aime » ❤ only.
    'tmdb|movie:13': ProfileItem(
      source: 'tmdb',
      itemId: 'movie:13',
      type: 'movie',
      title: 'Forrest Gump',
      isLiked: true,
      likedAt: DateTime(2026, 11, 13),
    ),
  });
}

class _Tmdb extends TmdbRepository {
  _Tmdb() : super(ApiClient(token: () => null));

  @override
  Future<Paged<RatedItem>> reviews(
    int profileId, {
    RatedType? type,
    RatedOrder order = RatedOrder.recent,
    int page = 1,
  }) async => Paged(
    items: [
      for (var i = 1; i <= 5; i++)
        RatedItem(
          type: RatedType.movie,
          id: i,
          title: 'Film noté $i',
          value: 7,
          comment: i == 1 ? 'Superbe.' : null,
          reviewId: 100 + i,
          likesCount: i == 1 ? 4 : 0,
        ),
    ],
    totalResults: 5,
  );
}

/// A member's reviews (« Commentaires et avis »): its rated comments, [titles] in this order.
TitleCommentPage _reviewsOf(String username, List<String> titles) => TitleCommentPage(
  comments: [
    for (final (i, title) in titles.indexed)
      TitleComment(
        id: 900 + i,
        author: SocialProfile(id: 2, username: username, name: username),
        body: i == 0 ? 'Superbe.' : '',
        title: (type: MediaType.movie, id: i + 1),
        titleName: title,
        rating: 7,
      ),
  ],
  total: titles.length,
);

const _social = SocialProfile(
  id: 2,
  username: 'lea',
  name: 'Léa',
  followersCount: 12,
  followingCount: 1,
  reviewsCount: 5,
  watchedCount: 34,
  listCount: 2,
  episodesCount: 42,
  // 5 days and 9 hours.
  watchMinutes: (5 * 24 + 9) * 60 + 12,
);

/// The « Activité » and the lists of a profile, without the network.
class _FakeNetwork extends NetworkRepository {
  _FakeNetwork() : super(ApiClient(token: () => null));

  @override
  Future<FeedPage> activity(String username, {int? before}) async => (
    items: [
      FeedItem.fromJson({
        'kind': 'liked',
        'activity_id': 4,
        'created_at': DateTime.now().toUtc().toIso8601String(),
        'title': {'type': 'movie', 'id': 603, 'title': 'Matrix'},
        'profiles': [
          {'id': 2, 'username': username, 'name': username},
        ],
      })!,
    ],
    next: null,
  );

  static final _lists = [
    SocialList.fromJson(const {
      'id': 3,
      'author': {'id': 2, 'username': 'lea', 'name': 'Léa'},
      'title': 'Top 10 de 2026',
      'items_count': 7,
      'is_mine': true,
    }),
  ];

  @override
  Future<Paged<SocialList>> myLists({String? item, int page = 1, ListSort sort = ListSort.recent}) async =>
      Paged(items: _lists);

  @override
  Future<Paged<SocialList>> memberLists(String username, {int page = 1, ListSort sort = ListSort.recent}) async =>
      Paged(items: _lists);
}

/// 3 unread notifications, nothing asked to the server.
class _ThreeUnread extends UnreadNotifications {
  @override
  int build() => 3;

  @override
  Future<void> refresh({bool force = false}) async {}
}

/// The button (or link) read [label] by screen readers.
Finder _pressable(String label) =>
    find.byWidgetPredicate((widget) => widget is VxFocusable && widget.semanticLabel == label);

Future<void> _pump(WidgetTester tester) async {
  _statsQueries.clear();
  tester.view.physicalSize = const Size(430, 3200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  Widget page(String text) => Scaffold(body: Text(text));
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const Scaffold(body: ProfileScreen())),
      GoRoute(path: '/lists/watchlist', builder: (_, _) => page('Page À voir')),
      GoRoute(path: '/lists/:id', builder: (_, state) => page('Liste ${state.pathParameters['id']}')),
      GoRoute(path: '/title/:type/:id', builder: (_, state) => page('Fiche ${state.pathParameters['id']}')),
      GoRoute(path: '/comments/:id', builder: (_, state) => page('Commentaire ${state.pathParameters['id']}')),
      GoRoute(path: '/reviews', builder: (_, _) => page('Page Mes avis')),
      GoRoute(path: '/settings', builder: (_, _) => page('Page Paramètres')),
      GoRoute(path: '/notifications', builder: (_, _) => page('Page Notifications')),
      GoRoute(path: '/profiles/edit/:id', builder: (_, state) => page('Modifier ${state.pathParameters['id']}')),
      GoRoute(path: '/profile/blocked-accounts', builder: (_, _) => page('Page Comptes bloqués')),
      GoRoute(path: '/profile/muted-accounts', builder: (_, _) => page('Page Comptes masqués')),
      GoRoute(path: '/profile/social/:section', builder: (_, state) => page('Page ${state.pathParameters['section']}')),
      GoRoute(path: '/profile/statistics', builder: (_, _) => const StatisticsScreen()),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        sessionProvider.overrideWith(_Signed.new),
        localStoreProvider.overrideWithValue(MemoryLocalStore()),
        libraryProvider.overrideWith(_Library.new),
        tmdbRepositoryProvider.overrideWithValue(_Tmdb()),
        networkRepositoryProvider.overrideWithValue(_FakeNetwork()),
        socialProfileProvider.overrideWith((ref, username) async => _social),
        titlesByIdProvider.overrideWith((ref, key) async => const <TitleRef, MediaItem>{}),
        memberReviewsProvider.overrideWith(
          (ref, key) async => _reviewsOf(key.$1, [for (var i = 1; i <= 5; i++) 'Film noté $i']),
        ),
        unreadNotificationsProvider.overrideWith(_ThreeUnread.new),
        profileStatisticsProvider.overrideWith((ref, key) async {
          _statsQueries.add(key);
          return _statistics;
        }),
      ],
      child: MaterialApp.router(theme: buildVixeoTheme(), routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the bell of the profile page opens « Notifications »', (tester) async {
    await _pump(tester);

    await tester.tap(_pressable('Notifications, 3 notifications non lues'));
    await tester.pumpAndSettle();
    expect(find.text('Page Notifications'), findsOneWidget);
  });

  testWidgets('shows the profile, its counters, its statistics card and its sections', (tester) async {
    await _pump(tester);

    expect(find.text('Léa'), findsOneWidget);
    expect(find.text('@lea'), findsOneWidget);
    expect(find.text('Fan de science-fiction.'), findsOneWidget);
    expect(_pressable('12 abonnés'), findsOneWidget);
    expect(_pressable('1 abonnement'), findsOneWidget);
    // The top of the page on the left (like Bingers): the avatar, then the name and @username
    // under it; following before followers.
    final page = tester.getRect(find.byType(ProfileView));
    final name = tester.getTopLeft(find.text('Léa')).dx;
    expect(name, lessThan(page.center.dx));
    expect(tester.getTopLeft(find.text('@lea')).dx, moreOrLessEquals(name, epsilon: 1));
    expect(tester.getCenter(find.byType(AvatarTile).first).dx, lessThan(page.center.dx));
    expect(
      tester.getCenter(_pressable('1 abonnement')).dx,
      lessThan(tester.getCenter(_pressable('12 abonnés')).dx),
    );
    // No « Modifier le profil » button nor « Paramètres »: « ⋮ » at the top right.
    expect(find.text('Modifier le profil'), findsNothing);
    expect(_pressable('Paramètres'), findsNothing);
    expect(_pressable('Plus d’options'), findsOneWidget);
    // « Notifications » (not in the navigation any more): next to « ⋮ », with its number.
    final bell = _pressable('Notifications, 3 notifications non lues');
    expect(bell, findsOneWidget);
    expect(tester.getCenter(bell).dx, lessThan(tester.getCenter(_pressable('Plus d’options')).dx));
    expect(find.text('3'), findsWidgets);
    // No invitation to choose « Mes 4 favoris ».
    expect(find.textContaining('Choisissez vos 4'), findsNothing);

    // No figure cards at the top any more (developer's request, 07/12/2026).
    expect(find.text('TEMPS DE VISIONNAGE'), findsNothing);

    // No tabs any more (developer's request, 16/12/2026): the statistics in a card at the top (the
    // time watched, films, shows and episodes, the first style), then the sections.
    expect(find.byWidgetPredicate((w) => w is VxFocusable && (w.semanticLabel ?? '').contains(', onglet ')), findsNothing);
    final card = _pressable(
      'Statistiques : 5 jours et 9 heures de visionnage. 20 films, 14 séries, 42 épisodes. Cinéphile, top 3 %. '
      'Voir toutes les statistiques',
    );
    expect(card, findsOneWidget);
    expect(find.textContaining('5 j 9 h', findRichText: true), findsWidgets);
    expect(tester.getTopLeft(card).dy, lessThan(tester.getTopLeft(find.text('Mes listes')).dy));
    expect(find.textContaining('Journal'), findsNothing);
    // « Profil »: « À voir » and my lists, my latest reviews (3), my J'aime and my titles watched.
    // A row of list cards like another app's (developer's request, 15/12/2026): « À voir » with its
    // series and movies, my lists, then a dashed « + » that creates one.
    expect(_pressable('À voir, 1 série • 1 film'), findsOneWidget);
    expect(find.text('Top 10 de 2026'), findsOneWidget);
    expect(_pressable('Nouvelle liste'), findsOneWidget);
    expect(find.text('Film noté 1'), findsOneWidget);
    expect(find.text('Film noté 3'), findsOneWidget);
    expect(find.text('Film noté 4'), findsNothing);
    expect(find.text('Mes J’aime'), findsOneWidget);
    expect(find.text('Forrest Gump'), findsWidgets);
    expect(find.text('Mes titres vus'), findsOneWidget);
    expect(find.text('Fight Club'), findsWidgets);
    double top(String text) => tester.getTopLeft(find.text(text).first).dy;
    expect(top('Mes listes'), lessThan(top('Mes avis')));
    expect(top('Mes avis'), lessThan(top('Mes J’aime')));
    expect(top('Mes J’aime'), lessThan(top('Mes titres vus')));

    // The activity: stories, opened by the avatar (like Instagram), with a green ring while
    // something is not seen yet.
    final container = ProviderScope.containerOf(tester.element(find.byType(ProfileScreen)));
    expect(container.read(hasUnseenStoriesProvider('lea')), isTrue);
    await tester.tap(_pressable('Activité de Léa'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('VOUS AIMEZ'), findsOneWidget);
    expect(find.text('Matrix'), findsOneWidget);
    expect(find.text('Voir la fiche'), findsOneWidget);
    // Mine: nothing to answer.
    expect(find.textContaining('Écrire à'), findsNothing);
    await tester.tap(_pressable('Fermer'));
    await tester.pumpAndSettle();
    // Everything seen: no more green ring.
    expect(container.read(hasUnseenStoriesProvider('lea')), isFalse);

    // The card opens the whole statistics: since ever, the styles with their rank among the viewers
    // of Vixeo (like Bingers), the figures, the genres; no « Jours actifs », « Jours de suite »,
    // « Mes mieux notés » nor « Bilan ».
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(find.text('Mes statistiques'), findsOneWidget);
    // The same statistics as the card (since ever): read once.
    expect(_statsQueries, [(username: 'lea', period: 'all', type: null)]);
    expect(
      find.bySemanticsLabel('Depuis toujours : 5 jours et 9 heures de visionnage, 20 films, 14 séries, 42 épisodes'),
      findsOneWidget,
    );
    expect(find.text('Mes styles'), findsOneWidget);
    expect(find.text('Cinéphile'), findsOneWidget);
    expect(find.text('Top 3 % des utilisateurs de Vixeo'), findsOneWidget);
    expect(find.text('Oiseau de nuit'), findsOneWidget);
    for (final gone in ['Jours actifs', 'Jours de suite', 'Mes mieux notés']) {
      expect(find.text(gone), findsNothing, reason: gone);
    }
    expect(find.textContaining('bilan'), findsNothing);
    expect(find.bySemanticsLabel('Note moyenne : 3,8 sur 5'), findsOneWidget);
    expect(find.text('Mois par mois'), findsOneWidget);
    expect(find.text('Genres préférés'), findsOneWidget);
    expect(find.text('Science-Fiction'), findsOneWidget);

    // « Filtrer »: the period (this week, this month, this year, a past year) and the content.
    await tester.tap(_pressable('Filtrer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Période : Depuis toujours'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cette semaine').last);
    await tester.pumpAndSettle();
    expect(find.text('Période : Cette semaine'), findsOneWidget);
    await tester.tap(find.text('Contenu : Films et séries'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Films').last);
    await tester.pumpAndSettle();
    expect(_statsQueries.last, (username: 'lea', period: 'week', type: 'movie'));
  });

  testWidgets('« ⋮ » of my page: a drop-down with the profile\'s actions', (tester) async {
    await _pump(tester);

    await tester.tap(_pressable('Plus d’options'));
    await tester.pumpAndSettle();
    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    const items = [
      'Modifier mon profil',
      'Paramètres',
      'Comptes bloqués',
      'Comptes masqués',
      'Se déconnecter',
    ];
    for (var i = 1; i < items.length; i++) {
      expect(top(items[i - 1]), lessThan(top(items[i])), reason: items[i]);
    }
    // Under its button, on the right.
    final button = tester.getRect(_pressable('Plus d’options'));
    expect(top('Modifier mon profil'), greaterThan(button.bottom));
    expect(tester.getTopRight(find.text('Modifier mon profil')).dx, lessThan(button.right));

    await tester.tap(find.text('Modifier mon profil'));
    await tester.pumpAndSettle();
    expect(find.text('Modifier 2'), findsOneWidget);

    await _pump(tester);
    await tester.tap(_pressable('Plus d’options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Comptes bloqués'));
    await tester.pumpAndSettle();
    expect(find.text('Page Comptes bloqués'), findsOneWidget);

    // Two pages (developer's request, 30/11/2026).
    await _pump(tester);
    await tester.tap(_pressable('Plus d’options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Comptes masqués'));
    await tester.pumpAndSettle();
    expect(find.text('Page Comptes masqués'), findsOneWidget);

    await _pump(tester);
    await tester.tap(_pressable('Plus d’options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Paramètres'));
    await tester.pumpAndSettle();
    expect(find.text('Page Paramètres'), findsOneWidget);
  });

  testWidgets('the time watched as the profile page writes it', (tester) async {
    expect(watchTimeLabel(0), (shown: '0 h', spoken: 'aucun'));
    expect(watchTimeLabel(40), (shown: '40 min', spoken: '40 minutes'));
    expect(watchTimeLabel(5 * 60 + 12), (shown: '5 h 12 min', spoken: '5 heures et 12 minutes'));
    expect(watchTimeLabel(60), (shown: '1 h', spoken: '1 heure'));
    expect(watchTimeLabel((2 * 24 + 4) * 60), (shown: '2 j 4 h', spoken: '2 jours et 4 heures'));
    // A month is 30 days.
    expect(
      watchTimeLabel(((3 * 30 + 21) * 24 + 9) * 60),
      (shown: '3 mois 21 j 9 h', spoken: '3 mois, 21 jours et 9 heures'),
    );
    expect(watchTimeLabel(30 * 24 * 60), (shown: '1 mois', spoken: '1 mois'));
  });

  testWidgets('the arrows open « À voir », every review, like and title watched', (tester) async {
    await _pump(tester);
    await tester.tap(_pressable('À voir, 1 série • 1 film'));
    await tester.pumpAndSettle();
    expect(find.text('Page À voir'), findsOneWidget);

    await _pump(tester);
    await tester.tap(_pressable('Voir tout : Mes avis'));
    await tester.pumpAndSettle();
    expect(find.text('Page Mes avis'), findsOneWidget);

    await _pump(tester);
    await tester.tap(_pressable('Voir tout : Mes J’aime'));
    await tester.pumpAndSettle();
    expect(find.text('Page liked'), findsOneWidget);

    await _pump(tester);
    await tester.ensureVisible(_pressable('Voir tout : Mes titres vus'));
    await tester.tap(_pressable('Voir tout : Mes titres vus'));
    await tester.pumpAndSettle();
    expect(find.text('Page watched'), findsOneWidget);
  });

  testWidgets('followers open their list', (tester) async {
    await _pump(tester);
    await tester.tap(_pressable('12 abonnés'));
    await tester.pumpAndSettle();
    expect(find.text('Page followers'), findsOneWidget);
  });

  testWidgets('a member\'s page: the same page and tabs, « Envoyer un message » left of « Suivre »', (tester) async {
    final social = await _pumpMember(tester);

    expect(find.text('Max'), findsOneWidget);
    expect(find.text('@max'), findsOneWidget);
    expect(find.text('Cinéphile.'), findsOneWidget);
    expect(_pressable('3 abonnés'), findsOneWidget);
    // No tabs: their statistics card, then their lists, reviews, J'aime and titles watched, one under the other.
    expect(
      find.byWidgetPredicate((w) => w is VxFocusable && (w.semanticLabel ?? '').startsWith('À voir, ')),
      findsOneWidget,
    );
    expect(find.text('Top 10 de 2026'), findsOneWidget);
    expect(_pressable('Nouvelle liste'), findsNothing);
    expect(find.text('Ses J’aime'), findsOneWidget);
    expect(find.text('Forrest Gump'), findsWidgets);
    expect(find.text('Ses titres vus'), findsOneWidget);
    expect(find.text('Le Parrain'), findsWidgets);

    // The message button just left of « Suivre » (not at the top any more).
    final message = _pressable('Envoyer un message à @max');
    expect(message, findsOneWidget);
    final follow = find.text('Suivre');
    expect(tester.getCenter(message).dx, lessThan(tester.getCenter(follow).dx));
    expect((tester.getCenter(message).dy - tester.getCenter(follow).dy).abs(), lessThan(20));

    await tester.tap(follow);
    await tester.pumpAndSettle();
    expect(social.calls, ['follow max']);

    // Their review (a rated comment) opens the comment and its replies.
    await tester.tap(find.text('Fight Club').first);
    await tester.pumpAndSettle();
    expect(find.text('Commentaire 900'), findsOneWidget);
  });

  testWidgets('a member\'s activity and statistics', (tester) async {
    await _pumpMember(tester);
    // Their activity: stories, opened by the avatar, with « Écrire à Max » and the heart.
    await tester.tap(_pressable('Activité de Max'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('AIME'), findsOneWidget);
    expect(find.text('Matrix'), findsOneWidget);
    expect(find.text('Écrire à Max'), findsOneWidget);
    expect(_pressable('J’aime'), findsOneWidget);
    await tester.tap(_pressable('Fermer'));
    await tester.pumpAndSettle();

    // Their statistics card opens their whole statistics.
    await tester.tap(find.byWidgetPredicate((w) => w is VxFocusable && (w.semanticLabel ?? '').startsWith('Statistiques : ')));
    await tester.pumpAndSettle();
    expect(find.text('Statistiques'), findsWidgets);
    expect(find.text('Mes statistiques'), findsNothing);
    expect(_statsQueries, [(username: 'max', period: 'all', type: null)]);
    expect(find.text('Ses styles'), findsOneWidget);
    expect(find.text('Oiseau de nuit'), findsOneWidget);
  });

  testWidgets('« Suivre en retour » for a member who follows me', (tester) async {
    const follower = SocialProfile(id: 7, username: 'max', name: 'Max', followsYou: true);
    await _pumpMember(tester, member: follower);
    expect(find.text('Suivre en retour'), findsOneWidget);
    expect(find.text('Suivre'), findsNothing);

  });

  testWidgets('« Abonné » once followed', (tester) async {
    const followed = SocialProfile(id: 7, username: 'max', name: 'Max', followStatus: FollowStatus.following);
    await _pumpMember(tester, member: followed);
    expect(find.text('Abonné'), findsOneWidget);
    expect(find.text('Ne plus suivre'), findsNothing);
  });

  testWidgets('a member\'s « À voir » and titles watched open whole', (tester) async {
    await _pumpMember(tester);
    await tester.tap(
      find.byWidgetPredicate((w) => w is VxFocusable && (w.semanticLabel ?? '').startsWith('À voir, ')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Page watchlist'), findsOneWidget);

    await _pumpMember(tester);
    await tester.ensureVisible(_pressable('Voir tout : Ses titres vus'));
    await tester.tap(_pressable('Voir tout : Ses titres vus'));
    await tester.pumpAndSettle();
    expect(find.text('Page watched'), findsOneWidget);
  });

  testWidgets('a member\'s followers: 20 first, the next ones as the list scrolls', (tester) async {
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final asked = <String>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          sessionProvider.overrideWith(_Signed.new),
        localStoreProvider.overrideWithValue(MemoryLocalStore()),
          libraryProvider.overrideWith(_Library.new),
          allGenresProvider.overrideWith((ref) async => const {MediaType.movie: <Genre>[], MediaType.tv: <Genre>[]}),
          socialConnectionsProvider.overrideWith((ref, key) async {
            asked.add('followers ${key.page}');
            final first = (key.page - 1) * 20 + 1;
            final last = key.page == 1 ? 20 : 25;
            return Paged(
              items: [
                for (var i = first; i <= last; i++) SocialProfile(id: 100 + i, username: 'fan$i', name: 'Fan $i'),
              ],
              page: key.page,
              totalPages: 2,
            );
          }),
        ],
        child: MaterialApp(
          theme: buildVixeoTheme(),
          home: const SocialCollectionScreen(section: 'followers', username: 'max'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(asked, ['followers 1']);
    expect(find.text('Fan 1'), findsOneWidget);
    // On the page margins: the first avatar lines up with the back arrow (no extra margin).
    expect(
      tester.getTopLeft(find.byType(AvatarTile).first).dx,
      moreOrLessEquals(tester.getTopLeft(find.bySemanticsLabel('Retour')).dx, epsilon: 12),
    );
    // At the top right, « Abonnés » (shown) and « Abonnements ».
    final shown = tester.widget<VxHeaderAction>(
      find.byWidgetPredicate((w) => w is VxHeaderAction && w.label == 'Abonnés'),
    );
    expect(shown.active, isTrue);
    expect(shown.onPressed, isNull);
    final other = tester.widget<VxHeaderAction>(
      find.byWidgetPredicate((w) => w is VxHeaderAction && w.label == 'Abonnements'),
    );
    expect(other.active, isFalse);
    expect(other.onPressed, isNotNull);
    expect(
      tester.getCenter(find.byWidgetPredicate((w) => w is VxHeaderAction && w.label == 'Abonnés')).dx,
      greaterThan(215),
    );
    await tester.scrollUntilVisible(find.text('Fan 25'), 400, scrollable: find.byType(Scrollable).last);
    expect(asked, ['followers 1', 'followers 2']);
  });

  testWidgets('a member\'s « À voir »: 20 titles first (their details in one request), then the next page', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final asked = <String>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          sessionProvider.overrideWith(_Signed.new),
        localStoreProvider.overrideWithValue(MemoryLocalStore()),
          libraryProvider.overrideWith(_Library.new),
          allGenresProvider.overrideWith((ref) async => const {MediaType.movie: <Genre>[], MediaType.tv: <Genre>[]}),
          socialTitlesProvider.overrideWith((ref, key) async {
            asked.add('à voir ${key.$2}');
            final first = (key.$2 - 1) * 20 + 1;
            final last = key.$2 == 1 ? 20 : 23;
            return Paged(
              items: [for (var i = first; i <= last; i++) MediaItem(id: i, type: MediaType.movie, title: 'Film $i')],
              page: key.$2,
              totalPages: 2,
            );
          }),
          titlesByIdProvider.overrideWith((ref, key) async {
            asked.add('titles ${key.split(',').length}');
            return const <TitleRef, MediaItem>{};
          }),
        ],
        child: MaterialApp(theme: buildVixeoTheme(), home: const Scaffold(body: MyListScreen(username: 'max'))),
      ),
    );
    await tester.pumpAndSettle();
    // The first page, and the catalog's details of its 20 titles in one request.
    expect(asked, ['à voir 1', 'titles 20']);
    await tester.scrollUntilVisible(
      find.bySemanticsLabel(RegExp(r'^Film 23\b')),
      400,
      scrollable: find.byType(Scrollable).last,
    );
    expect(asked, ['à voir 1', 'titles 20', 'à voir 2', 'titles 3']);
  });

  testWidgets('a member\'s « À voir », with the search and the filters of mine', (tester) async {
    tester.view.physicalSize = const Size(430, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          sessionProvider.overrideWith(_Signed.new),
        localStoreProvider.overrideWithValue(MemoryLocalStore()),
          libraryProvider.overrideWith(_Library.new),
          allGenresProvider.overrideWith((ref) async => const {MediaType.movie: <Genre>[], MediaType.tv: <Genre>[]}),
          socialTitlesProvider.overrideWith(
            (ref, key) async => const Paged(items: [
              MediaItem(id: 1, type: MediaType.movie, title: 'Dune', year: 2021),
              MediaItem(id: 2, type: MediaType.tv, title: 'Les Hautes Terres', year: 2011),
            ]),
          ),
          titlesByIdProvider.overrideWith((ref, key) async => const <TitleRef, MediaItem>{}),
        ],
        child: MaterialApp(theme: buildVixeoTheme(), home: const Scaffold(body: MyListScreen(username: 'max'))),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('À voir'), findsOneWidget);
    expect(find.byType(PosterCard), findsNWidgets(2));
    // No channels in a member's list.
    expect(find.text('Chaînes TV'), findsNothing);

    // « Filtrer » at the top right (developer's request, 09/12/2026): « Type : Séries ».
    await tester.tap(
      find.byWidgetPredicate((w) => w is VxFocusable && (w.semanticLabel ?? '').startsWith('Filtrer')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Type : Tout'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Séries').last);
    await tester.pumpAndSettle();
    // « Filtrer » stays open after a choice: a tap outside closes it.
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    expect(find.byType(PosterCard), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'dune');
    await tester.pumpAndSettle();
    expect(find.text('Aucun résultat'), findsOneWidget);
  });

  testWidgets('my reviews, with no TMDb account to link', (tester) async {
    await _pump(tester);
    expect(find.text('Lier mon compte TMDb'), findsNothing);
    expect(find.text('Film noté 1'), findsOneWidget);
  });

  testWidgets('« Paramètres »: no « Profil », « Avancé », « Comptes bloqués » nor « Se déconnecter »', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(600, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionProvider.overrideWith(_Signed.new),
        localStoreProvider.overrideWithValue(MemoryLocalStore()),
          appVersionProvider.overrideWith((ref) async => const InstalledVersion(version: '1.0.0', build: 401)),
        ],
        child: MaterialApp(theme: buildVixeoTheme(), home: const Scaffold(body: ProfileSettingsScreen())),
      ),
    );
    await tester.pumpAndSettle();

    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    // In the « ⋮ » of the profile page now.
    for (final gone in [
      'PROFIL',
      'Changer de profil',
      'Modifier le profil',
      'Gérer les profils',
      'Biographie',
      'Réseaux sociaux',
      'Comptes bloqués',
      'Comptes masqués',
      'Avancé',
      'Se déconnecter',
    ]) {
      expect(find.text(gone), findsNothing, reason: gone);
    }
    // « Confidentialité »: a row of « Compte » that opens its page (01/12/2026), no group here.
    expect(find.text('CONFIDENTIALITÉ'), findsNothing);
    expect(find.bySemanticsLabel('Confidentialité'), findsOneWidget);
    expect(top('COMPTE'), lessThan(top('Confidentialité')));
    expect(top('Confidentialité'), lessThan(top('GÉNÉRAL')));
    expect(find.bySemanticsLabel(RegExp(r'^Compte privé')), findsNothing);
    // « Messages » (01/12/2026): a row of « Général », after « Notifications »; « Qui peut m’écrire »
    // is on its page.
    expect(find.text('MESSAGES'), findsNothing);
    expect(find.bySemanticsLabel('Messages'), findsOneWidget);
    expect(find.textContaining('Qui peut m’écrire'), findsNothing);
    expect(top('Notifications'), lessThan(top('Messages')));
    expect(top('Messages'), lessThan(top('À PROPOS')));
    // The home rows are arranged here (no button on the home page any more).
    expect(top('GÉNÉRAL'), lessThan(top('Rangées de l’accueil')));
    // « Lecture » without its value on the right; the spoilers are in « Lecture » now.
    expect(find.bySemanticsLabel('Lecture'), findsOneWidget);
    expect(find.text('Version originale'), findsNothing);
    expect(find.textContaining('Masquer les spoilers'), findsNothing);
    expect(top('Rangées de l’accueil'), lessThan(top('À PROPOS')));
    expect(find.text('Version'), findsOneWidget);
    expect(find.text('1.0.0 (401)'), findsOneWidget);
    // No « Licences » (01/12/2026).
    expect(find.text('Licences'), findsNothing);
    // « Vos données »: import from another app and export (07/12/2026), between « Compte » and
    // « Général ».
    expect(top('Connecter une TV'), lessThan(top('VOS DONNÉES')));
    expect(top('Importer mes données'), lessThan(top('Exporter mes données')));
    expect(top('Exporter mes données'), lessThan(top('GÉNÉRAL')));
  });

  testWidgets('« Messages »: « Qui peut m’écrire », everyone by default, a tap chooses at once', (tester) async {
    tester.view.physicalSize = const Size(600, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final auth = _SavingAuth();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sessionProvider.overrideWith(_Signed.new), authRepositoryProvider.overrideWithValue(auth)],
        child: MaterialApp(theme: buildVixeoTheme(), home: const MessageSettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Messages'), findsOneWidget);
    expect(find.text('QUI PEUT M’ÉCRIRE'), findsOneWidget);
    expect(find.bySemanticsLabel('Tout le monde, choisi'), findsOneWidget);
    expect(find.bySemanticsLabel('Les personnes que je suis'), findsOneWidget);
    expect(find.bySemanticsLabel('Personne'), findsOneWidget);

    await tester.tap(find.text('Personne'));
    await tester.pumpAndSettle();
    expect(auth.updates, [
      {'messages_from': 'nobody'},
    ]);
    expect(find.bySemanticsLabel('Personne, choisi'), findsOneWidget);
    expect(find.bySemanticsLabel('Tout le monde'), findsOneWidget);
  });

  testWidgets('« Confidentialité »: its own page, with the private account, search engines and friends', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(600, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sessionProvider.overrideWith(_Signed.new)],
        child: MaterialApp(theme: buildVixeoTheme(), home: const PrivacySettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Confidentialité'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Compte privé, désactivé')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Afficher mon profil dans les moteurs de recherche, activé')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Retrouver mes amis')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Laisser mes amis me retrouver, activé')), findsOneWidget);
    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(top('PROFIL'), lessThan(top('AMIS')));
  });

  testWidgets('« Partager le profil »: share it, send it to a friend or copy its link', (tester) async {
    final sharer = _FakeSharer();
    const shared = SocialProfile(
      id: 7,
      username: 'max',
      name: 'Max',
      shareUrl: 'https://www.vixeo.app/max',
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionProvider.overrideWith(_Signed.new),
        localStoreProvider.overrideWithValue(MemoryLocalStore()),
          linkSharerProvider.overrideWithValue(sharer),
          socialProfileProvider.overrideWith((ref, username) async => shared),
          networkRepositoryProvider.overrideWithValue(_FakeNetwork()),
          socialTitlesProvider.overrideWith((ref, key) async => const Paged<MediaItem>(items: [])),
          socialLikedProvider.overrideWith((ref, key) async => const Paged<MediaItem>(items: [])),
          socialWatchedProvider.overrideWith((ref, key) async => const Paged<MediaItem>(items: [])),
            socialReviewsProvider.overrideWith((ref, key) async => const Paged<RatedItem>(items: [])),
          titlesByIdProvider.overrideWith((ref, key) async => const <TitleRef, MediaItem>{}),
        ],
        child: MaterialApp(theme: buildVixeoTheme(), home: const PublicProfileScreen(username: 'max')),
      ),
    );
    await tester.pumpAndSettle();

    // The same drop-down as « Partager » of a title page (developer's request, 07/12/2026).
    await tester.tap(find.bySemanticsLabel('Partager le profil'));
    await tester.pumpAndSettle();
    expect(find.text('Partager via…'), findsOneWidget);
    expect(find.text('Envoyer à un ami'), findsOneWidget);
    expect(find.text('Copier le lien'), findsOneWidget);
    await tester.tap(find.text('Partager via…'));
    await tester.pumpAndSettle();
    expect(sharer.texts.single, 'Le profil de Max (@max) sur Vixeo\nhttps://www.vixeo.app/max');

    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.tap(find.bySemanticsLabel('Partager le profil'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copier le lien'));
    await tester.pumpAndSettle();
    expect(copied, ['https://www.vixeo.app/max']);
    expect(find.text('Lien copié'), findsOneWidget);
  });

  test('a profile\'s link opens the profile', () {
    // www.vixeo.app/lea (like Twitter): a path no page of the app has.
    expect(memberOfLink('/lea', unknownPage: true), 'lea');
    expect(memberOfLink('/lea'), isNull);
    expect(memberOfLink('/a', unknownPage: true), isNull);
    expect(memberOfLink('/Max_9', unknownPage: true), 'Max_9');
    // No other address (old ones are not kept).
    expect(memberOfLink('/@lea', unknownPage: true), isNull);
    expect(memberOfLink('/member/lea'), isNull);
    expect(memberOfLink('/home'), isNull);
  });

  testWidgets('www.vixeo.app/lea opens the profile; the app\'s own pages stay theirs', (tester) async {
    // The same redirect and last route as the app's router (router.dart).
    final router = GoRouter(
      initialLocation: '/search',
      redirect: (_, state) {
        final member = memberOfLink(state.uri.path, unknownPage: state.fullPath == profileLinkPath);
        return member == null ? null : '/member/$member';
      },
      routes: [
        GoRoute(path: '/home', builder: (_, _) => const Text('Accueil')),
        GoRoute(path: '/search', builder: (_, _) => const Text('Recherche')),
        GoRoute(path: '/member/:username', builder: (_, state) => Text('Membre ${state.pathParameters['username']}')),
        profileLinkRoute(),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    expect(find.text('Recherche'), findsOneWidget);

    router.go('/lea');
    await tester.pumpAndSettle();
    expect(find.text('Membre lea'), findsOneWidget);
    router.go('/search');
    await tester.pumpAndSettle();
    expect(find.text('Recherche'), findsOneWidget);
    // Not a username: home.
    router.go('/a');
    await tester.pumpAndSettle();
    expect(find.text('Accueil'), findsOneWidget);
  });

  test('the member search never shows the active profile itself (reached from « Profil »)', () async {
    final container = ProviderContainer(
      overrides: [
        sessionProvider.overrideWith(_Signed.new),
        localStoreProvider.overrideWithValue(MemoryLocalStore()),
        socialRepositoryProvider.overrideWithValue(_SearchSocial([_social, _member])),
      ],
    );
    addTearDown(container.dispose);

    // Kept alive while read (autoDispose providers).
    container.listen(socialSearchProvider('a'), (_, _) {});
    container.listen(socialSearchProvider('le'), (_, _) {});
    final found = await container.read(socialSearchProvider('a').future);
    expect(found, isEmpty);
    final members = await container.read(socialSearchProvider('le').future);
    // « lea » is the active profile: left out, even if the API returned it.
    expect(members.map((p) => p.username), ['max']);
  });


  testWidgets('a private account: its header only, and « Suivre » sends a request', (tester) async {
    const private = SocialProfile(
      id: 7,
      username: 'max',
      name: 'Max',
      followersCount: 3,
      followingCount: 1,
      isPrivate: true,
      canView: false,
    );
    final social = await _pumpMember(tester, member: private, followAnswer: FollowStatus.requested);

    expect(find.text('Max'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is Icon && w.semanticLabel == 'Compte privé'), findsOneWidget);
    expect(find.text('Ce compte est privé'), findsOneWidget);
    // Its activity, lists, likes and reviews are not asked for.
    expect(_pressable('Activité de Max'), findsNothing);
    expect(find.text('Ses J’aime'), findsNothing);
    expect(find.text('Ses avis'), findsNothing);
    expect(find.text('Fight Club'), findsNothing);

    await tester.tap(find.text('Suivre'));
    await tester.pumpAndSettle();
    expect(social.calls, ['follow max']);
    expect(find.text('Demande d’abonnement envoyée à @max'), findsOneWidget);
  });

  testWidgets('a request waiting: « Demande envoyée » withdraws it', (tester) async {
    const waiting = SocialProfile(
      id: 7,
      username: 'max',
      name: 'Max',
      isPrivate: true,
      canView: false,
      followStatus: FollowStatus.requested,
    );
    final social = await _pumpMember(tester, member: waiting);

    expect(find.textContaining('Votre demande d’abonnement est envoyée'), findsOneWidget);
    await tester.tap(find.text('Demande envoyée'));
    await tester.pumpAndSettle();
    expect(social.calls, ['unfollow max']);
    expect(find.text('Demande d’abonnement annulée'), findsOneWidget);
  });

  testWidgets('unfollowing a private account is confirmed first', (tester) async {
    const followed = SocialProfile(
      id: 7,
      username: 'max',
      name: 'Max',
      isPrivate: true,
      followStatus: FollowStatus.following,
    );
    final social = await _pumpMember(tester, member: followed);

    // Followed: its reviews are shown; the button says « Abonné ».
    expect(find.text('Ses avis'), findsOneWidget);
    await tester.tap(find.text('Abonné'));
    await tester.pumpAndSettle();
    expect(find.text('Ne plus suivre @max ?'), findsOneWidget);
    expect(social.calls, isEmpty);

    await tester.tap(find.text('Ne plus suivre').last);
    await tester.pumpAndSettle();
    expect(social.calls, ['unfollow max']);
  });

  testWidgets('the social networks of a profile: icons only, on one line', (tester) async {
    const linked = SocialProfile(
      id: 7,
      username: 'max',
      name: 'Max',
      bio: 'Cinéphile.',
      followsYou: true,
      socialLinks: [
        SocialLink(network: SocialNetwork.instagram, handle: 'max.films', url: 'https://www.instagram.com/max.films'),
        SocialLink(network: SocialNetwork.website, handle: 'https://www.max.fr/', url: 'https://www.max.fr/'),
      ],
    );
    await _pumpMember(tester, member: linked);

    // Icons only (developer's request, 01/12/2026): the handles are for screen readers.
    expect(find.text('@max.films'), findsNothing);
    expect(find.text('max.fr'), findsNothing);
    final instagram = _pressable('Instagram : @max.films');
    final website = _pressable('Site web : max.fr');
    expect(instagram, findsOneWidget);
    expect(website, findsOneWidget);
    expect(tester.getCenter(instagram).dy, tester.getCenter(website).dy);

    // « @max » then « Te suit » on its line, then the bio, then the counts.
    final handle = tester.getCenter(find.text('@max'));
    final badge = tester.getCenter(find.text('Te suit'));
    expect(badge.dy, closeTo(handle.dy, 2));
    expect(badge.dx, greaterThan(handle.dx));
    expect(tester.getTopLeft(find.text('Cinéphile.')).dy, greaterThan(handle.dy));
    expect(
      tester.getTopLeft(find.text('Cinéphile.')).dy,
      lessThan(tester.getTopLeft(find.textContaining('Abonné').first).dy),
    );
  });

  testWidgets('« Te suit » in the lists of accounts', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                AccountTile(profile: SocialProfile(id: 7, username: 'max', name: 'Max', followsYou: true)),
                AccountTile(profile: SocialProfile(id: 8, username: 'lea', name: 'Léa')),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.text('Te suit'), findsOneWidget);
    expect(_pressable('Max, @max, te suit'), findsOneWidget);
    expect(_pressable('Léa, @lea'), findsOneWidget);
  });

  testWidgets('my reviews are my rated comments: their stars, a press opens the comment', (tester) async {
    await _pump(tester);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is VxFocusable && (widget.semanticLabel ?? '') == 'Film noté 1, 3,5 sur 5, Superbe., 0 commentaire, 0 J’aime, 0 vue',
      ),
      findsOneWidget,
    );
    expect(find.byType(ReviewLikeButton), findsNothing);
  });
}

class _FakeSocial extends SocialRepository {
  _FakeSocial({this.followAnswer = FollowStatus.following})
    : super(ApiClient(token: () => null));

  /// What following a member gives: at once (public account), or a request (private).
  final FollowStatus followAnswer;
  final calls = <String>[];

  @override
  Future<FollowStatus> follow(String username) async {
    calls.add('follow $username');
    return followAnswer;
  }

  @override
  Future<void> unfollow(String username) async => calls.add('unfollow $username');

  @override
  Future<ReviewLikeState> likeReview(int reviewId, {required bool liked}) async {
    calls.add('${liked ? 'like' : 'unlike'} $reviewId');
    return (liked: liked, likesCount: liked ? 3 : 2);
  }
}

const _member = SocialProfile(
  id: 7,
  username: 'max',
  name: 'Max',
  bio: 'Cinéphile.',
  followersCount: 3,
  followingCount: 0,
  reviewsCount: 1,
  watchedCount: 9,
  listCount: 1,
);

Future<_FakeSocial> _pumpMember(
  WidgetTester tester, {
  SocialProfile member = _member,
  FollowStatus followAnswer = FollowStatus.following,
}) async {
  _statsQueries.clear();
  tester.view.physicalSize = const Size(430, 3200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final social = _FakeSocial(followAnswer: followAnswer);
  Widget page(String text) => Scaffold(body: Text(text));
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const PublicProfileScreen(username: 'max')),
      GoRoute(
        path: '/member/:username/statistics',
        builder: (_, state) => StatisticsScreen(username: state.pathParameters['username']),
      ),
      GoRoute(path: '/member/:username/:section', builder: (_, state) => page('Page ${state.pathParameters['section']}')),
      GoRoute(path: '/title/:type/:id', builder: (_, state) => page('Fiche ${state.pathParameters['id']}')),
      GoRoute(path: '/comments/:id', builder: (_, state) => page('Commentaire ${state.pathParameters['id']}')),
      GoRoute(path: '/lists/:id', builder: (_, state) => page('Liste ${state.pathParameters['id']}')),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        sessionProvider.overrideWith(_Signed.new),
        localStoreProvider.overrideWithValue(MemoryLocalStore()),
        libraryProvider.overrideWith(_Library.new),
        socialRepositoryProvider.overrideWithValue(social),
        networkRepositoryProvider.overrideWithValue(_FakeNetwork()),
        socialWatchedProvider.overrideWith(
          (ref, key) async => const Paged(items: [MediaItem(id: 238, type: MediaType.movie, title: 'Le Parrain', year: 1972)]),
        ),
        socialProfileProvider.overrideWith((ref, username) async => member),
        socialTitlesProvider.overrideWith(
          (ref, key) async => const Paged(items: [MediaItem(id: 438631, type: MediaType.movie, title: 'Dune', year: 2021)]),
        ),
        socialReviewsProvider.overrideWith(
          (ref, key) async => const Paged(items: [
            RatedItem(type: RatedType.movie, id: 550, title: 'Fight Club', value: 9, reviewId: 31, likesCount: 2),
          ]),
        ),
        socialLikedProvider.overrideWith(
          (ref, key) async => const Paged(items: [MediaItem(id: 13, type: MediaType.movie, title: 'Forrest Gump', year: 1994)]),
        ),
        titlesByIdProvider.overrideWith((ref, key) async => const <TitleRef, MediaItem>{}),
        memberReviewsProvider.overrideWith((ref, key) async => _reviewsOf(key.$1, ['Fight Club'])),
        profileStatisticsProvider.overrideWith((ref, key) async {
          _statsQueries.add(key);
          return _statistics;
        }),
      ],
      child: MaterialApp.router(theme: buildVixeoTheme(), routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return social;
}

class _FakeSharer extends LinkSharer {
  bool opens = true;
  final texts = <String>[];

  @override
  bool get hasShareSheet => true;

  @override
  Future<bool> share({required String text, String? subject}) async {
    if (opens) texts.add(text);
    return opens;
  }
}

class _SearchSocial extends SocialRepository {
  _SearchSocial(this.found) : super(ApiClient(token: () => null));

  final List<SocialProfile> found;

  @override
  Future<List<SocialProfile>> search(String query) async => found;

  @override
  Future<SocialProfile> profile(String username) async => found.firstWhere((p) => p.username == username);
}

/// The statistics asked for, in order.
final _statsQueries = <StatsQuery>[];

final _statistics = ProfileStatistics.fromJson({
  'year': DateTime.now().year,
  'figures': {
    'titles': 34,
    'movies': 20,
    'shows': 14,
    'episodes': 42,
    'minutes': (5 * 24 + 9) * 60,
    'rewatches': 2,
    'reviews': 5,
    'comments': 1,
    'average_rating': 7.6,
    'liked': 3,
    'to_watch': 2,
    'active_days': 30,
    'longest_streak': 4,
  },
  'genres': [
    {'name': 'Science-Fiction', 'count': 12, 'share': 0.4},
    {'name': 'Drame', 'count': 8, 'share': 0.27},
  ],
  'months': [
    {'month': '${DateTime.now().year}-01', 'count': 3},
    {'month': '${DateTime.now().year}-02', 'count': 5},
  ],
  'weekdays': [1, 2, 3, 4, 5, 6, 7],
  'hours': List.filled(24, 1),
  'decades': [
    {'decade': 1990, 'count': 4},
  ],
  'ratings': [0, 0, 0, 0, 1, 1, 2, 1, 0, 0],
  'top_shows': [
    {'id': 1399, 'title': 'Les Hautes Terres', 'poster_url': null, 'episodes': 20},
  ],
  'best_rated': [
    {'type': 'movie', 'id': 550, 'title': 'Fight Club', 'poster_url': null, 'value': 9.0},
  ],
  'styles': [
    {
      'key': 'cinephile',
      'name': 'Cinéphile',
      'emoji': '🎬',
      'description': 'Vous regardez plus de films que de séries.',
      'top_percent': 3,
    },
    {'key': 'night_owl', 'name': 'Oiseau de nuit', 'emoji': '🦉', 'description': 'La nuit.', 'top_percent': 12},
  ],
});
