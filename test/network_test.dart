import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:vixeo/core/api/api_client.dart';
import 'package:vixeo/core/theme.dart';
import 'package:vixeo/core/widgets/focusable.dart';
import 'package:vixeo/features/auth/auth_repository.dart';
import 'package:vixeo/features/auth/models.dart';
import 'package:vixeo/features/auth/session.dart';
import 'package:vixeo/features/catalog/models.dart';
import 'package:vixeo/features/library/library.dart';
import 'package:vixeo/features/messages/messages.dart';
import 'package:vixeo/features/network/actions.dart';
import 'package:vixeo/features/network/comments.dart';
import 'package:vixeo/features/network/feed_screen.dart';
import 'package:vixeo/features/network/list_screen.dart';
import 'package:vixeo/features/network/network.dart';
import 'package:vixeo/features/network/profile_sections.dart';
import 'package:vixeo/features/network/rate_prompt.dart';
import 'package:vixeo/features/network/widgets.dart';
import 'package:vixeo/features/profiles/avatars.dart';
import 'package:vixeo/features/profiles/profile_preferences_screen.dart';
import 'package:vixeo/features/social/social_repository.dart';

// The social network of movies and TV shows (developer's request, 23/11/2026;
// vixeo_backend/docs/social.md): models, the « Fil d'actualité » (reviews, lists, titles watched
// and liked), the « Activité » of a profile, « Ajouter à une liste » (« À voir » first), comments
// with spoilers, and the rating proposed at the end of playback with its setting.

class _Session extends SessionController {
  _Session([this.profile = const Profile(id: 2, name: 'Léa', username: 'lea')]);

  final Profile profile;

  @override
  SessionState build() => SessionState(status: SessionStatus.signedIn, token: 't', profile: profile);
}

/// Nothing synced yet: nothing « À voir ».
class _EmptyLibrary extends LibraryController {
  @override
  Future<LibraryState> build() async => const LibraryState({});
}

class _NoUnreadMessages extends UnreadMessages {
  @override
  int build() => 0;

  @override
  Future<void> refresh({bool force = false}) async {}
}

const _lea = {'id': 2, 'username': 'lea', 'name': 'Léa', 'avatar': null};
const _max = {'id': 7, 'username': 'max', 'name': 'Max', 'avatar': null};

Map<String, dynamic> _review({int id = 31, bool spoilers = false, String comment = 'Une claque visuelle.'}) => {
  'review_id': id,
  'type': 'movie',
  'id': 693134,
  'title': 'Dune : Deuxième Partie',
  'year': 2024,
  'value': 9,
  'comment': comment,
  'rated_at': '2026-11-22T20:00:00+00:00',
  'poster_url': null,
  'likes_count': 4,
  'liked': false,
  'author': _max,
  'contains_spoilers': spoilers,
  'comments_count': 2,
  'is_mine': false,
};

const _list = {
  'id': 3,
  'author': _max,
  'title': 'Mon top 10 de 2026',
  'description': 'Les meilleurs de l’année.',
  'items_count': 7,
  'cover': <String>[],
  'likes_count': 12,
  'liked': true,
  'comments_count': 1,
  'is_mine': false,
  'updated_at': '2026-11-23T08:00:00+00:00',
};

class _FakeNetwork extends NetworkRepository {
  _FakeNetwork() : super(ApiClient(token: () => null));

  final calls = <String>[];
  final stored = <SocialComment>[];

  @override
  Future<FeedPage> feed({int? before}) async {
    calls.add('following');
    return _following;
  }

  FeedPage get _following => (
    items: [
      FeedItem.fromJson({'kind': 'review', 'activity_id': 10, 'created_at': '2026-11-23T09:00:00+00:00', 'review': _review()})!,
      FeedItem.fromJson({'kind': 'list', 'activity_id': 9, 'list': _list})!,
      FeedItem.fromJson({
        'kind': 'watched',
        'activity_id': 8,
        'title': {'type': 'movie', 'id': 550, 'title': 'Fight Club', 'year': 1999},
        'profiles': [_lea, _max],
        'profiles_count': 2,
      })!,
      FeedItem.fromJson({
        'kind': 'liked',
        'activity_id': 7,
        'title': {'type': 'movie', 'id': 603, 'title': 'Matrix', 'year': 1999},
        'profiles': [_max],
        'profiles_count': 1,
      })!,
    ],
    next: null,
  );

  /// The « Activité » of a member: each action with its date.
  @override
  Future<FeedPage> activity(String username, {int? before}) async {
    calls.add('activity $username${before == null ? '' : ' before $before'}');
    // The next page: the end.
    if (before != null) return (items: <FeedItem>[], next: null);
    return (
      items: [
        FeedItem.fromJson({
          'kind': 'liked',
          'activity_id': 4,
          'created_at': DateTime.now().toUtc().toIso8601String(),
          'title': {'type': 'movie', 'id': 603, 'title': 'Matrix'},
          'profiles': [_lea],
        })!,
        FeedItem.fromJson({
          'kind': 'watched',
          'activity_id': 3,
          'created_at': '2025-03-12T20:15:00Z',
          'title': {'type': 'tv', 'id': 1399, 'title': 'Les Hautes Terres'},
          'profiles': [_lea],
          'episodes_count': 3,
        })!,
      ],
      next: 2,
    );
  }

  /// My lists, and which ones have the title asked.
  @override
  Future<Paged<SocialList>> myLists({String? item, int page = 1, ListSort sort = ListSort.recent}) async {
    calls.add('my lists $item');
    return Paged(items: [SocialList.fromJson({..._list, 'author': _lea, 'is_mine': true, 'contains': true})]);
  }

  @override
  Future<SocialList> removeFromList(int id, MediaItem title) async {
    calls.add('remove ${title.id} from $id');
    return SocialList.fromJson({..._list, 'author': _lea});
  }

  /// « Pour toi »: a member I don't follow.
  @override
  Future<FeedPage> forYou({int page = 1}) async {
    calls.add('for you $page');
    return (
      items: [
        FeedItem.fromJson({
          'kind': 'review',
          'activity_id': 20,
          'review': {
            ..._review(id: 40, comment: 'Découvert grâce à Vixeo.'),
            'author': {'id': 11, 'username': 'ines', 'name': 'Inès'},
          },
        })!,
      ],
      next: null,
    );
  }

  @override
  Future<List<Suggestion>> suggestions() async => [
    (profile: SocialProfile.fromJson(const {'id': 9, 'username': 'nina', 'name': 'Nina'}), compatibility: 82, reason: ''),
  ];

  @override
  Future<({List<SocialComment> comments, bool hasMore})> comments(CommentSubject subject, {int? before}) async =>
      (comments: List.of(stored), hasMore: false);

  @override
  Future<SocialComment> comment(CommentSubject subject, String body, {bool spoilers = false}) async {
    calls.add('comment ${subject.list ? 'list' : 'review'} ${subject.id}: $body${spoilers ? ' (spoilers)' : ''}');
    return SocialComment(
      id: 50,
      author: SocialProfile.fromJson(_lea),
      body: body,
      spoilers: spoilers,
      isMine: true,
      canDelete: true,
    );
  }
}

class _FakeProfiles extends AuthRepository {
  _FakeProfiles() : super(ApiClient(token: () => null));

  final updates = <Map<String, Object?>>[];

  @override
  Future<Profile> updateProfile(int profileId, Map<String, Object?> fields) async {
    updates.add(fields);
    return Profile.fromJson({'id': 2, 'name': 'Léa', 'username': 'lea', ...fields});
  }
}

Finder _pressable(String label) =>
    find.byWidgetPredicate((widget) => widget is VxFocusable && widget.semanticLabel == label);

Future<_FakeNetwork> _pump(WidgetTester tester, Widget home, {List<Override> overrides = const []}) async {
  tester.view.physicalSize = const Size(430, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final network = _FakeNetwork();
  Widget page(String text) => Scaffold(body: Text(text));
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => Scaffold(body: home)),
      GoRoute(path: '/reviews/:id', builder: (_, state) => page('Avis ${state.pathParameters['id']}')),
      GoRoute(path: '/lists/:id', builder: (_, state) => page('Liste ${state.pathParameters['id']}')),
      GoRoute(path: '/title/:type/:id', builder: (_, state) => page('Fiche ${state.pathParameters['id']}')),
      GoRoute(path: '/member/:username', builder: (_, state) => page('Membre ${state.pathParameters['username']}')),
      GoRoute(path: '/profile/preferences', builder: (_, state) => page('Paramètres ${state.uri.query}')),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sessionProvider.overrideWith(_Session.new),
        networkRepositoryProvider.overrideWithValue(network),
        unreadMessagesProvider.overrideWith(_NoUnreadMessages.new),
        avatarCatalogProvider.overrideWith((ref) async => const <AvatarLicense>[]),
        ...overrides,
      ],
      child: MaterialApp.router(theme: buildVixeoTheme(), routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return network;
}

void main() {
  group('models', () {
    test('a review, a list and a title watched, from the feed', () {
      final review = FeedItem.fromJson({'kind': 'review', 'activity_id': 1, 'review': _review(spoilers: true)});
      expect(review, isA<FeedReview>());
      final post = (review! as FeedReview).review;
      expect(post.id, 31);
      expect(post.author.username, 'max');
      expect(post.spoilers, isTrue);
      expect(post.commentsCount, 2);
      expect(post.item.likesCount, 4);
      expect(post.title.title, 'Dune : Deuxième Partie');

      // A « Top 10 » is a list like the others: in the order its author chose, 100 titles at most.
      final list = SocialList.fromJson(_list);
      expect(list.summary, '7 titres');
      expect(SocialList.maxItems, 100);
      expect(titleCount(1), '1 titre');
      expect(titleCount(0), 'Aucun titre');
      // Like another app's lists (developer's request, 15/12/2026): series and movies.
      expect(listCount(showsCount: 5, moviesCount: 1), '5 séries • 1 film');
      expect(listCount(showsCount: 1, moviesCount: 0), '1 série • 0 film');
      final typed = SocialList.fromJson({
        ..._list,
        'movies_count': 2,
        'shows_count': 5,
        'title_type': 'tv',
        'open_to_all': true,
        'can_add': true,
        'backdrops': ['https://image.tmdb.org/t/p/w780/a.jpg'],
        'banner_url': null,
        'items': [
          {'type': 'tv', 'id': 1399, 'item_id': 'tv:1399', 'title': 'GoT', 'can_remove': true},
          {'type': 'tv', 'id': 1400, 'item_id': 'tv:1400', 'title': 'Autre', 'can_remove': false},
        ],
      });
      expect(typed.summary, '5 séries • 2 films');
      expect(typed.titleType, ListTitleType.tv);
      expect(typed.titleType.takes(MediaType.movie), isFalse);
      expect(typed.openToAll && typed.canAdd, isTrue);
      expect(typed.removable, {'tv:1399'});
      expect(typed.backdrops, hasLength(1));
      // Who watched a title of « Films vus par tes amis » (their avatars under the poster).
      final watcher = CardWatcher.fromJson(const {'username': 'max', 'name': '', 'avatar': 'cat'});
      expect(watcher.name, '@max');
      expect(watcher.avatar, 'cat');
      expect(list.copyWith(liked: false, likesCount: 11).likesCount, 11);

      FeedWatched watched(List<Map<String, dynamic>> profiles, int count, {int episodes = 0}) =>
          FeedItem.fromJson({
                'kind': 'watched',
                'activity_id': 2,
                'title': {'type': 'tv', 'id': 1399, 'title': 'Les Hautes Terres'},
                'profiles': profiles,
                'profiles_count': count,
                'episodes_count': episodes,
              })!
              as FeedWatched;
      expect(watched([_lea], 1).sentence, 'Léa a vu');
      expect(watched([_lea, _max], 2).sentence, 'Léa et Max ont vu');
      expect(watched([_lea, _max], 4).sentence, 'Léa, Max et 2 autres ont vu');
      expect(watched([_lea], 1, episodes: 3).sentence, 'Léa a vu 3 épisodes de');
      expect(watched([_lea], 1).title.type, MediaType.tv);
      // Liked (« J'aime »), grouped the same way.
      FeedLiked liked(List<Map<String, dynamic>> profiles, int count) =>
          FeedItem.fromJson({
                'kind': 'liked',
                'activity_id': 4,
                'title': {'type': 'movie', 'id': 603, 'title': 'Matrix'},
                'profiles': profiles,
                'profiles_count': count,
              })!
              as FeedLiked;
      expect(liked([_lea], 1).sentence, 'Léa aime');
      expect(liked([_lea, _max], 2).sentence, 'Léa et Max aiment');
      expect(liked([_lea, _max], 3).sentence, 'Léa, Max et 1 autre aiment');
      // A kind this app doesn't know: not shown.
      expect(FeedItem.fromJson({'kind': 'tweet', 'activity_id': 3}), isNull);
    });

    test('the social part of a title and the year', () {
      final social = TitleSocial.fromJson({
        'friends': [
          {..._max, 'rating': 8.5, 'review_id': 31},
        ],
        'friends_count': 3,
        'friends_average': 7.8,
        'reviews': [_review()],
        'reviews_count': 12,
        'lists': [_list],
      });
      expect(social.friends.single.rating, 8.5);
      expect(social.friends.single.reviewId, 31);
      expect(social.friendsAverage, 7.8);
      expect(social.isEmpty, isFalse);
      expect(const TitleSocial().isEmpty, isTrue);

    });

    test('a title, a review or a list sent in a message', () {
      final title = SharedCard.fromJson(const {
        'type': 'title',
        'media_type': 'movie',
        'id': 550,
        'title': 'Fight Club',
        'year': 1999,
        'poster_url': 'https://image.tmdb.org/t/p/w342/f.jpg',
      });
      expect(title.path, '/title/movie/550');
      expect(title.subtitle, 'Film · 1999');
      expect(title.images, hasLength(1));

      final review = SharedCard.fromJson(const {
        'type': 'review',
        'review_id': 31,
        'title': 'Les Hautes Terres',
        'season_number': 1,
        'episode_number': 2,
        'value': 8.5,
        'excerpt': 'Superbe.',
        'author': _max,
      });
      expect(review.path, '/reviews/31');
      expect(review.title, 'Les Hautes Terres · S1 · É2');
      expect(review.subtitle, 'Avis de @max · ★ 4,5/5');

      final list = SharedCard.fromJson(const {'type': 'list', 'list_id': 3, 'title': 'Top', 'items_count': 10});
      expect(list.path, '/lists/3');
      expect(list.subtitle, 'Liste · 10 titres');

      final message = ChatMessage.fromJson(const {
        'id': 1,
        'sender_profile_id': 7,
        'body': '',
        'shared': {'type': 'list', 'list_id': 3, 'title': 'Top', 'items_count': 1},
      });
      expect(message.shared?.kind, 'list');
      expect(ChatMessage.fromJson(const {'id': 2, 'sender_profile_id': 7, 'body': 'Salut'}).shared, isNull);
    });

    test('the end of playback: the credits of a video of 3 minutes or more', () {
      const movie = Duration(minutes: 120);
      // 8 % of the movie, 5 minutes at most.
      expect(atTheEnd(const Duration(minutes: 114), movie), isFalse);
      expect(atTheEnd(const Duration(minutes: 115), movie), isTrue);
      const episode = Duration(minutes: 40);
      expect(atTheEnd(const Duration(minutes: 36), episode), isFalse);
      expect(atTheEnd(const Duration(minutes: 37, seconds: 30), episode), isTrue);
      // Too short (a trailer), or no duration (live).
      expect(atTheEnd(const Duration(minutes: 2), const Duration(minutes: 2)), isFalse);
      expect(atTheEnd(Duration.zero, Duration.zero), isFalse);
    });

    test('a profile proposes to rate at the end by default', () {
      expect(Profile.fromJson({'id': 1, 'name': 'A'}).rateAfterWatching, isTrue);
      expect(Profile.fromJson({'id': 1, 'name': 'A', 'rate_after_watching': false}).rateAfterWatching, isFalse);
      // An older API: no first launch.
      expect(Profile.fromJson({'id': 1, 'name': 'A'}).onboarded, isTrue);
      expect(Profile.fromJson({'id': 1, 'name': 'A', 'onboarded': false}).onboarded, isFalse);
    });
  });

  testWidgets('« Fil d’actualité »: « Pour toi » first, then « Abonnements »', (tester) async {
    final network = await _pump(tester, const FeedScreen());

    expect(find.text('Fil d’actualité'), findsOneWidget);
    // « Pour toi » by default: the whole network; no tabs, « Filtrer » chooses.
    expect(_pressable('Pour toi, onglet 1 sur 2'), findsNothing);
    expect(_pressable('Filtrer'), findsOneWidget);
    expect(find.text('Découvert grâce à Vixeo.'), findsOneWidget);
    expect(find.text('Inès'), findsOneWidget);
    expect(network.calls, ['for you 1']);
    // « Messages » has its own place in the navigation, not here.
    expect(_pressable('Messages'), findsNothing);

    await _showFollowing(tester);
    expect(_pressable('Filtrer, filtres actifs'), findsOneWidget);
    expect(network.calls, ['for you 1', 'following']);
    expect(find.text('Découvert grâce à Vixeo.'), findsNothing);
    // A review: its author, its title, its stars, its comment.
    expect(find.text('Max'), findsWidgets);
    expect(find.text('Dune : Deuxième Partie'), findsOneWidget);
    expect(find.text('4,5/5'), findsOneWidget);
    expect(find.text('Une claque visuelle.'), findsOneWidget);
    // A list (a « Top 10 » is a list like the others).
    expect(find.text('TOP 10'), findsNothing);
    expect(find.text('Mon top 10 de 2026'), findsOneWidget);
    expect(find.text('7 titres'), findsOneWidget);
    // Watched and liked, grouped, in the format of a list (16/12/2026): the member at the top, the
    // title's image, its name, then « Vu par Léa et Max · Film · … » or « Aimé · … ».
    expect(find.textContaining('Vu par Léa et Max · Film'), findsOneWidget);
    expect(find.textContaining('Aimé · '), findsOneWidget);
    expect(find.textContaining('ont vu'), findsNothing);
    // Accounts to follow.
    expect(find.text('Comptes à suivre'), findsOneWidget);
    expect(find.text('82 % de goûts en commun'), findsOneWidget);
  });

  testWidgets('a post opens its review, its list or its title', (tester) async {
    Future<void> following() async {
      await _pump(tester, const FeedScreen());
      await _showFollowing(tester);
    }

    await following();
    await tester.tap(find.text('Une claque visuelle.'));
    await tester.pumpAndSettle();
    expect(find.text('Avis 31'), findsOneWidget);

    await following();
    await tester.tap(find.text('Mon top 10 de 2026'));
    await tester.pumpAndSettle();
    expect(find.text('Liste 3'), findsOneWidget);

    await following();
    await tester.tap(find.textContaining('Vu par Léa et Max'));
    await tester.pumpAndSettle();
    expect(find.text('Fiche 550'), findsOneWidget);

    await following();
    await tester.tap(find.textContaining('Aimé · '));
    await tester.pumpAndSettle();
    expect(find.text('Fiche 603'), findsOneWidget);
  });

  testWidgets('an empty list of mine: « Liste », its name, a sentence in the middle, « Ajouter des titres » at the bottom', (
    tester,
  ) async {
    await _pump(
      tester,
      const ListDetailsScreen(id: 9),
      overrides: [
        listProvider.overrideWith(
          (ref, id) async => SocialList.fromJson({
            ..._list,
            'id': 9,
            'title': 'Test',
            'items_count': 0,
            'is_mine': true,
            'can_add': true,
            'items': <Map<String, dynamic>>[],
          }),
        ),
      ],
    );
    // « Liste » in the header, then its name; edit, share and delete at the top right.
    expect(find.text('Liste'), findsOneWidget);
    expect(find.text('Test'), findsOneWidget);
    for (final label in ['Modifier la liste', 'Partager la liste', 'Supprimer la liste']) {
      expect(find.byWidgetPredicate((w) => w is VxFocusable && w.semanticLabel == label), findsOneWidget);
    }
    expect(find.text('Pas encore de titre dans cette liste.'), findsOneWidget);
    final add = find.byWidgetPredicate((w) => w is VxFocusable && w.semanticLabel == 'Ajouter des titres');
    expect(add, findsOneWidget);
    // Fixed at the bottom of the page.
    expect(tester.getCenter(add).dy, greaterThan(2000));
  });

  testWidgets('« Créer une liste »: banner, name, description', (tester) async {
    await _pump(tester, const ListEditorScreen());
    expect(find.text('Créer une liste'), findsOneWidget);
    for (final label in ['BANNIÈRE', 'NOM', 'DESCRIPTION']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('Automatique'), findsOneWidget);
    // No type of titles nor « ajouts de tous » (developer's request, 15/12/2026).
    expect(find.text('Séries TV'), findsNothing);
    expect(find.text('Autoriser les ajouts de tous'), findsNothing);
  });

  testWidgets('« Ajouter à une liste »: « À voir » first, then my lists', (tester) async {
    final network = await _pump(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showAddToList(context, const MediaItem(id: 550, type: MediaType.movie, title: 'Fight Club')),
          child: const Text('Ouvrir'),
        ),
      ),
      overrides: [libraryProvider.overrideWith(_EmptyLibrary.new)],
    );
    await tester.tap(find.text('Ouvrir'));
    await tester.pumpAndSettle();

    expect(find.text('Ajouter « Fight Club » à une liste'), findsOneWidget);
    expect(network.calls, ['my lists movie:550']);
    expect(_pressable('À voir, Aucun titre'), findsOneWidget);
    expect(_pressable('Mon top 10 de 2026, 7 titres, contient ce titre'), findsOneWidget);
    expect(find.text('Nouvelle liste'), findsOneWidget);
    expect(find.text('Nouveau top 10'), findsNothing);

    await tester.tap(_pressable('Mon top 10 de 2026, 7 titres, contient ce titre'));
    await tester.pumpAndSettle();
    expect(network.calls, contains('remove 550 from 3'));
    expect(find.text('Retiré de « Mon top 10 de 2026 »'), findsOneWidget);
  });

  testWidgets('spoilers stay hidden until « Afficher »', (tester) async {
    await _pump(
      tester,
      ReviewPostHarness(review: SocialReview.fromJson(_review(spoilers: true, comment: 'Le héros meurt à la fin.'))),
    );
    final blurred = find.ancestor(of: find.text('Le héros meurt à la fin.'), matching: find.byType(ImageFiltered));
    expect(blurred, findsOneWidget);
    await tester.tap(_pressable('Contient des spoilers. Afficher'));
    await tester.pumpAndSettle();
    expect(find.text('Le héros meurt à la fin.'), findsOneWidget);
    expect(blurred, findsNothing);
  });

  testWidgets('a comment, with « Contient des spoilers »', (tester) async {
    final network = await _pump(
      tester,
      const SingleChildScrollView(
        padding: EdgeInsets.all(16),
        child: CommentsSection(subject: (list: false, id: 31)),
      ),
    );
    expect(find.text('Aucun commentaire'), findsOneWidget);
    expect(find.text('Lancez la conversation.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Je ne m’y attendais pas !');
    await tester.tap(_pressable('Contient des spoilers, désactivé'));
    await tester.pump();
    await tester.tap(find.text('Publier'));
    await tester.pumpAndSettle();
    expect(network.calls, ['comment review 31: Je ne m’y attendais pas ! (spoilers)']);
    // Mine: shown as written.
    expect(find.text('Je ne m’y attendais pas !'), findsOneWidget);
  });

  testWidgets('the end of a movie: « Noter », « Plus tard », and the way to the setting', (tester) async {
    var closed = 0;
    final finished = (
      title: const MediaItem(id: 550, type: MediaType.movie, title: 'Fight Club'),
      season: null,
      episode: null,
    );
    await _pump(tester, RateAfterWatchingCard(finished: finished, onClose: () => closed++));

    expect(find.text('Vous avez terminé'), findsOneWidget);
    expect(find.text('Fight Club'), findsOneWidget);
    await tester.tap(find.text('Plus tard'));
    await tester.pump();
    expect(closed, 1);

    await tester.tap(_pressable('Ne plus proposer de noter : désactiver dans les paramètres'));
    await tester.pumpAndSettle();
    // « Paramètres du profil », on « Proposer de noter à la fin ».
    expect(find.text('Paramètres setting=rate'), findsOneWidget);
  });

  testWidgets('« Proposer de noter à la fin » can be turned off, and has the focus when asked', (tester) async {
    final auth = _FakeProfiles();
    tester.view.physicalSize = const Size(520, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(auth),
          sessionProvider.overrideWith(_Session.new),
        ],
        child: MaterialApp(theme: buildVixeoTheme(), home: const ProfilePreferencesScreen(setting: 'rate')),
      ),
    );
    await tester.pumpAndSettle();

    final row = _pressable('Proposer de noter à la fin, activé');
    expect(row, findsOneWidget);
    expect(tester.widget<VxFocusable>(row).autofocus, isTrue);
    // The first setting of the page doesn't take it.
    final audio = find.byWidgetPredicate(
      (w) => w is VxFocusable && (w.semanticLabel ?? '').startsWith('Langue audio préférée'),
    );
    expect(tester.widget<VxFocusable>(audio).autofocus, isFalse);

    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(auth.updates, [
      {'rate_after_watching': false},
    ]);
    expect(find.text('Note plus proposée à la fin de la lecture'), findsOneWidget);
  });
}

/// A review post alone on a page.
class ReviewPostHarness extends StatelessWidget {
  const ReviewPostHarness({super.key, required this.review});

  final SocialReview review;

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [ReviewPost(review: review)]);
}

/// « Filtrer » of the « Fil d’actualité » → « Afficher » → « Abonnements ».
Future<void> _showFollowing(WidgetTester tester) async {
  await tester.tap(_pressable('Filtrer'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Afficher : Pour toi'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Abonnements').last);
  await tester.pumpAndSettle();
  // The menu stays open, with the new value; a tap outside closes it.
  expect(find.text('Afficher : Abonnements'), findsOneWidget);
  await tester.tapAt(const Offset(4, 4));
  await tester.pumpAndSettle();
}
