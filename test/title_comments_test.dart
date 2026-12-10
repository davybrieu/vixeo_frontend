import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vixeo/core/widgets/page_header.dart';
import 'package:vixeo/core/widgets/focusable.dart';
import 'package:go_router/go_router.dart';
import 'package:vixeo/core/api/api_client.dart';
import 'package:vixeo/core/theme.dart';
import 'package:vixeo/features/auth/models.dart';
import 'package:vixeo/features/auth/session.dart';
import 'package:vixeo/features/catalog/catalog_repository.dart' show TitleRef, titlesByIdProvider;
import 'package:vixeo/features/catalog/models.dart';
import 'package:vixeo/features/messages/messages.dart' show SharedCard;
import 'package:vixeo/features/network/comment_composer_screen.dart' show mentionQueryAt, mentionStartAt;
import 'package:vixeo/features/network/member_reviews.dart';
import 'package:vixeo/features/network/title_comments.dart';
import 'package:vixeo/features/tmdb/rating_form.dart' show RatingStars, StarRow;
import 'package:vixeo/features/network/title_comments_screen.dart';
import 'package:vixeo/features/notifications/inbox.dart';
import 'package:vixeo/features/social/social_repository.dart';

// Comments on a movie or a TV show or a review, as on Twitter and Bingers
// (vixeo_backend/docs/social.md).

class _Signed extends SessionController {
  @override
  SessionState build() => const SessionState(
    status: SessionStatus.signedIn,
    token: 't',
    profile: Profile(id: 1, name: 'Léa'),
  );
}

const _lea = SocialProfile(id: 1, username: 'lea', name: 'Léa');
const _max = SocialProfile(id: 2, username: 'max', name: 'Max');
const TitleRef _fightClub = (type: MediaType.movie, id: 550);

TitleComment _comment(
  int id,
  SocialProfile author,
  String body, {
  int? parent,
  int likes = 0,
  int replies = 0,
  bool liked = false,
  bool spoilers = false,
  double? rating,
  String? translation,
  String? language,
  CommentAttachment? attachment,
}) => TitleComment(
  id: id,
  author: author,
  body: body,
  parentId: parent,
  likesCount: likes,
  repliesCount: replies,
  liked: liked,
  spoilers: spoilers,
  rating: rating,
  isMine: author.id == _lea.id,
  canDelete: author.id == _lea.id,
  title: _fightClub,
  titleName: 'Fight Club',
  translation: translation,
  language: language,
  attachment: attachment,
  shareUrl: 'https://vixeo.app/comments/$id',
);

const _swing = GiphyGif(
  id: 'swing1',
  title: 'Swing',
  url: 'https://media1.giphy.com/media/swing1/giphy.webp',
  previewUrl: 'https://media1.giphy.com/media/swing1/200w.webp',
  width: 480,
  height: 270,
);

/// The API's comments, in memory.
class _FakeComments extends TitleCommentsRepository {
  _FakeComments() : super(ApiClient(token: () => null));

  final calls = <String>[];
  var top = <TitleComment>[
    _comment(1, _max, 'Le twist final, quel choc.', likes: 3, replies: 1, rating: 9),
    _comment(2, _lea, 'Un classique.', rating: 6),
    _comment(4, _max, 'I do not understand.', translation: 'Je ne comprends pas.', language: 'en', rating: 7),
    _comment(5, _max, 'Tyler n’existe pas.', spoilers: true, rating: 8),
    _comment(6, _lea, 'Quelqu’un l’a vu au cinéma ?'),
  ];
  var answers = <TitleComment>[_comment(3, _lea, 'Je ne l’avais pas vu venir.', parent: 1)];

  @override
  Future<TitleCommentPage> comments(
    CommentTarget target, {
    CommentSort sort = CommentSort.popular,
    bool following = false,
    CommentReviews? reviews,
    double? minRating,
    int page = 1,
  }) async {
    calls.add(
      'comments ${sort.api} ${following ? 'following' : 'all'} ${reviews?.api ?? '-'}'
      '${minRating == null ? '' : ' ≥$minRating'} $page',
    );
    // A review's rating: only those that have one, at least [minRating].
    final found = switch (reviews) {
      CommentReviews.withReview => top.where((c) => c.rating != null && c.rating! >= (minRating ?? 0)).toList(),
      CommentReviews.withoutReview => top.where((c) => c.rating == null).toList(),
      null => top,
    };
    return TitleCommentPage(comments: sort == CommentSort.popular ? found : found.reversed.toList(), total: found.length);
  }

  @override
  Future<TitleCommentPage> replies(int id, {int page = 1}) async {
    calls.add('replies $id');
    final found = answers.where((c) => c.parentId == id).toList();
    return TitleCommentPage(comments: found, total: found.length);
  }

  @override
  Future<TitleCommentThread> thread(int id) async {
    calls.add('thread $id');
    final comment = [...top, ...answers].firstWhere((c) => c.id == id);
    return (
      comment: comment,
      ancestors: [if (comment.parentId != null) top.firstWhere((c) => c.id == comment.parentId)],
      title: _fightClub,
      titleName: 'Fight Club',
      reviewAuthor: null,
    );
  }

  @override
  Future<TitleComment> add(
    CommentTarget target,
    String body, {
    bool spoilers = false,
    double? rating,
    int? parentId,
    CommentPhoto? photo,
    String? gifId,
  }) async {
    calls.add(
      'add ${parentId ?? '-'} $body${spoilers ? ' (spoilers)' : ''}${gifId == null ? '' : ' (gif $gifId)'}'
      '${rating == null ? '' : ' (rating $rating)'}',
    );
    return _comment(9, _lea, body, parent: parentId, rating: rating, attachment: gifId == null ? null : _swing.attachment);
  }

  @override
  Future<TitleCommentPage> memberReviews(
    String username, {
    int page = 1,
    ReviewFilters filters = const ReviewFilters(),
  }) async {
    calls.add('reviews ${filters.query}');
    final found = top.where((c) => c.rating != null && (filters.type != MediaType.tv)).toList();
    return TitleCommentPage(comments: found, total: found.length, genres: const ['Action', 'Drame']);
  }

  /// My review of a title: Léa's rated comment.
  @override
  Future<TitleComment?> myReview(TitleRef title) async {
    calls.add('my-review');
    return top.where((c) => c.isMine && c.rating != null && c.parentId == null).firstOrNull;
  }

  @override
  Future<TitleComment> update(
    int id,
    String body, {
    bool spoilers = false,
    double? rating,
    bool removeAttachment = false,
    String? gifId,
  }) async {
    calls.add('update $id $body${rating == null ? '' : ' (rating $rating)'}');
    return _comment(id, _lea, body, rating: rating);
  }

  @override
  Future<({bool liked, int likesCount})> like(int id, {required bool liked}) async {
    calls.add('${liked ? 'like' : 'unlike'} $id');
    final likes = top.firstWhere((c) => c.id == id).likesCount;
    return (liked: liked, likesCount: liked ? likes + 1 : likes);
  }

  @override
  Future<void> hide(int id, {bool hidden = true}) async => calls.add('${hidden ? 'hide' : 'unhide'} $id');

  @override
  Future<GifPage> gifs(String query, {int page = 1}) async {
    calls.add('gifs "$query" $page');
    return (available: true, gifs: [_swing], hasMore: false);
  }
}

/// « + », then « Un commentaire » or « Un avis ».
Future<void> _write(WidgetTester tester, {bool review = false}) async {
  await tester.tap(find.bySemanticsLabel('Écrire un commentaire'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(review ? 'Un avis' : 'Un commentaire'));
  await tester.pumpAndSettle();
}

Future<void> _pump(WidgetTester tester, _FakeComments comments, String location) async {
  tester.view.physicalSize = const Size(430, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: location,
    routes: [
      GoRoute(
        path: '/title/:type/:id/comments',
        builder: (_, state) => TitleCommentsScreen(
          type: MediaType.parse(state.pathParameters['type']),
          id: int.parse(state.pathParameters['id']!),
          title: state.uri.queryParameters['title'],
        ),
      ),
      GoRoute(
        path: '/comments/:id',
        builder: (_, state) => CommentThreadScreen(id: int.parse(state.pathParameters['id']!)),
      ),
      GoRoute(path: '/reviews', builder: (_, _) => const MemberReviewsScreen(username: 'lea', mine: true)),
      GoRoute(path: '/title/:type/:id', builder: (_, state) => Text('Fiche ${state.pathParameters['id']}')),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sessionProvider.overrideWith(_Signed.new),
        titleCommentsRepositoryProvider.overrideWithValue(comments),
        titlesByIdProvider.overrideWith((ref, key) async => const <TitleRef, MediaItem>{}),
        socialSearchProvider.overrideWith(
          (ref, query) async => query.toLowerCase().startsWith('le')
              ? const [SocialProfile(id: 7, username: 'lea', name: 'Léa')]
              : const <SocialProfile>[],
        ),
      ],
      child: MaterialApp.router(theme: buildVixeoTheme(), routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('reads a comment, a page of them, its target and the notifications about one', () {
    final comment = TitleComment.fromJson({
      'id': 4,
      'parent_id': 1,
      'review_id': 31,
      'author': {'id': 2, 'username': 'max', 'name': 'Max'},
      'body': 'What an ending.',
      'language': 'en',
      'translation': 'Quelle fin.',
      'attachment': {'kind': 'gif', 'url': 'https://media1.giphy.com/media/a/giphy.webp', 'width': 480, 'height': 270},
      'contains_spoilers': true,
      'created_at': '2026-11-30T10:00:00+00:00',
      'likes_count': 2,
      'replies_count': 1,
      'liked': true,
      'is_mine': false,
      'can_delete': false,
      'share_url': 'https://vixeo.app/comments/4',
      'title': {'type': 'tv', 'id': 1399, 'title': 'Game of Thrones'},
    });
    expect((comment.id, comment.parentId, comment.author.username), (4, 1, 'max'));
    expect((comment.spoilers, comment.likesCount, comment.repliesCount, comment.liked), (true, 2, 1, true));
    expect(comment.title, (type: MediaType.tv, id: 1399));
    expect(comment.titleName, 'Game of Thrones');
    expect((comment.isTranslated, comment.translation, comment.language), (true, 'Quelle fin.', 'en'));
    expect((comment.attachment!.isGif, comment.attachment!.aspectRatio), (true, 480 / 270));
    expect(comment.shareUrl, 'https://vixeo.app/comments/4');
    // On a review: the review's comments.
    expect(comment.target, const CommentTarget.review(31, (type: MediaType.tv, id: 1399)));
    expect(comment.target.path, '/social/reviews/31/comments');
    expect(const CommentTarget.title(_fightClub).path, '/social/titles/movie/550/comments');
    expect(comment.copyWith(liked: false, likesCount: 1).likesCount, 1);
    expect(comment.copyWith(liked: false).attachment, isNotNull);
    expect(translatedFrom('en'), 'Traduit depuis l’anglais');
    expect(translatedFrom('DE'), 'Traduit depuis l’allemand');
    expect(translatedFrom('xx'), 'Traduit');

    final page = TitleCommentPage.fromJson({
      'data': [
        {'id': 1, 'author': {'id': 2, 'username': 'max'}, 'body': 'a', 'title': {'type': 'movie', 'id': 550}},
      ],
      'meta': {'current_page': 1, 'last_page': 3, 'total': 41},
    });
    expect((page.comments.length, page.hasMore, page.total), (1, true, 41));
    expect(page.comments.single.attachment, isNull);

    final reply = Activity.fromJson({
      'id': 8,
      'type': 'title_comment_reply',
      'actor': {'id': 2, 'username': 'max', 'name': 'Max'},
      'title_comment': {'id': 12, 'type': 'movie', 'tmdb_id': 550, 'title': 'Fight Club', 'body': 'Tellement d’accord.', 'contains_spoilers': false},
    });
    expect(reply.type, ActivityType.titleCommentReply);
    expect(reply.message, 'a répondu à votre commentaire sur Fight Club : « Tellement d’accord. »');
    // Its thread opens.
    expect(reply.path, '/comments/12');
    final like = Activity.fromJson({
      'id': 9,
      'type': 'title_comment_like',
      'actor': {'id': 2, 'username': 'max', 'name': 'Max'},
      'title_comment': {'id': 4, 'type': 'movie', 'tmdb_id': 550, 'title': 'Fight Club', 'body': 'Un classique.'},
    });
    expect(like.message, 'aime votre commentaire sur Fight Club.');
    expect(like.path, '/comments/4');
    // A photo alone on my review: « Photo »; its thread opens.
    final onReview = Activity.fromJson({
      'id': 10,
      'type': 'review_comment',
      'actor': {'id': 2, 'username': 'max', 'name': 'Max'},
      'review': {'review_id': 31, 'type': 'movie', 'id': 550, 'title': 'Fight Club', 'value': 9},
      'title_comment': {'id': 14, 'type': 'movie', 'tmdb_id': 550, 'title': 'Fight Club', 'body': '', 'attachment': 'photo', 'review_id': 31},
    });
    expect(onReview.message, 'a commenté votre avis sur Fight Club : « Photo »');
    expect(onReview.path, '/comments/14');
    // Mentioned in a comment (developer's request, 02/12/2026): its thread opens.
    final mention = Activity.fromJson({
      'id': 11,
      'type': 'title_comment_mention',
      'actor': {'id': 2, 'username': 'max', 'name': 'Max'},
      'title_comment': {'id': 15, 'type': 'movie', 'tmdb_id': 550, 'title': 'Fight Club', 'body': 'Vu avec @lea.'},
    });
    expect(mention.message, 'vous a mentionné dans un commentaire sur Fight Club : « Vu avec @lea. »');
    expect(mention.path, '/comments/15');

    // « @le » being typed: the username to look for; not in an address, not before 2 letters.
    expect(mentionQueryAt('Vu avec @le', 11), 'le');
    expect(mentionQueryAt('@lea', 4), 'lea');
    expect(mentionQueryAt('Vu avec @l', 10), isNull);
    expect(mentionQueryAt('lea@mail', 8), isNull);
    expect(mentionQueryAt('Vu avec @lea et', 15), isNull);
    expect(mentionStartAt('Vu avec @le', 11), 8);

    // Sent in a message.
    final card = SharedCard.fromJson(const {
      'type': 'comment',
      'comment_id': 14,
      'title': 'Fight Club',
      'excerpt': 'Quelle fin !',
      'author': {'id': 2, 'username': 'max'},
    });
    expect((card.kind, card.path, card.subtitle, card.excerpt), ('comment', '/comments/14', 'Commentaire de @max', 'Quelle fin !'));
  });

  testWidgets('« Commentaires et avis » as in Bingers: tabs, sort, J’aime, a translation, spoilers', (tester) async {
    final comments = _FakeComments();
    await _pump(tester, comments, '/title/movie/550/comments?title=Fight%20Club');

    expect(find.text('Commentaires et avis'), findsOneWidget);
    // Not the title's name (developer's request, 02/12/2026).
    expect(find.text('Fight Club'), findsNothing);
    // No « Tous » / « Abonnements » tabs: in « Filtrer » (developer's request, 09/12/2026).
    expect(find.text('Abonnements'), findsNothing);
    expect(find.text('Le twist final, quel choc.'), findsOneWidget);
    expect(find.text('Un classique.'), findsOneWidget);
    expect(comments.calls, ['comments popular all - 1']);
    // With and without a review by default: the stars of the reviews, and the other comments.
    expect(find.byType(StarRow), findsWidgets);
    expect(find.text('Quelqu’un l’a vu au cinéma ?'), findsOneWidget);

    // A J'aime, shown at once.
    await tester.tap(find.bySemanticsLabel(RegExp('^J’aime, 3 J’aime')));
    await tester.pumpAndSettle();
    expect(comments.calls.last, 'like 1');
    expect(find.bySemanticsLabel(RegExp('^Je n’aime plus, 4 J’aime')), findsOneWidget);

    // Written in English: the French translation, and the original on demand.
    expect(find.text('Je ne comprends pas.'), findsOneWidget);
    expect(find.text('I do not understand.'), findsNothing);
    await tester.ensureVisible(find.text('Je ne comprends pas.'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel(RegExp('^Traduit depuis l’anglais. Afficher l’original')));
    await tester.pumpAndSettle();
    expect(find.text('I do not understand.'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^Traduit depuis l’anglais. Afficher la traduction')), findsOneWidget);

    // Spoilers: blurred until a tap.
    final blurred = find.ancestor(of: find.text('Tyler n’existe pas.'), matching: find.byType(ImageFiltered));
    expect(blurred, findsOneWidget);
    await tester.tap(find.bySemanticsLabel(RegExp('^Contient des spoilers. Afficher')));
    await tester.pumpAndSettle();
    expect(find.text('Tyler n’existe pas.'), findsOneWidget);
    expect(blurred, findsNothing);

    // « Filtrer » → « Comptes : Abonnements », then the sort of the header.
    await tester.tap(find.bySemanticsLabel('Filtrer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Comptes : Tous'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Abonnements').last);
    await tester.pumpAndSettle();
    expect(comments.calls.last, 'comments popular following - 1');
    expect(find.text('Comptes : Abonnements'), findsOneWidget);
    // « Filtrer » stays open after a choice: a tap outside closes it.
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Trier : Populaires'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Récents'));
    await tester.pumpAndSettle();
    expect(comments.calls.last, 'comments recent following - 1');
    expect(find.bySemanticsLabel('Trier : Récents'), findsOneWidget);
  });

  testWidgets('« Avec avis »: a minimum rating and a sort by rating; « Sans avis »: the others', (tester) async {
    final comments = _FakeComments();
    await _pump(tester, comments, '/title/movie/550/comments');
    Future<void> close() async {
      // « Filtrer » stays open after a choice (developer's request, 09/12/2026): a tap outside.
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
    }

    // « Filtrer » at the top right: « Afficher : Les deux » by default; « Avec avis », at least 4
    // stars (8 on 10), in the same menu.
    await tester.tap(find.bySemanticsLabel('Filtrer'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Note minimale'), findsNothing);
    await tester.tap(find.text('Afficher : Les deux'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Avec avis').last);
    await tester.pumpAndSettle();
    expect(comments.calls.last, 'comments popular all with 1');
    await tester.tap(find.text('Note minimale : toutes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('4 étoiles et plus'));
    await tester.pumpAndSettle();
    expect(comments.calls.last, 'comments popular all with ≥8.0 1');
    await close();
    expect(find.bySemanticsLabel('Filtrer, filtres actifs'), findsOneWidget);
    expect(find.text('Un classique.'), findsNothing);
    expect(find.text('Quelqu’un l’a vu au cinéma ?'), findsNothing);

    // The best rated first.
    await tester.tap(find.bySemanticsLabel('Trier : Populaires'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Meilleures notes'));
    await tester.pumpAndSettle();
    expect(comments.calls.last, 'comments rating all with ≥8.0 1');

    // Without a review: no rating to filter nor to sort by.
    await tester.tap(find.bySemanticsLabel('Filtrer, filtres actifs'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Afficher : Avec avis'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sans avis').last);
    await tester.pumpAndSettle();
    expect(comments.calls.last, 'comments popular all without 1');
    expect(find.textContaining('Note minimale'), findsNothing);
    // « Réinitialiser les filtres »: both again.
    await tester.tap(find.text('Réinitialiser les filtres'));
    await tester.pumpAndSettle();
    expect(comments.calls.last, 'comments popular all - 1');
    await close();
    expect(find.text('Quelqu’un l’a vu au cinéma ?'), findsOneWidget);
    expect(find.bySemanticsLabel('Filtrer'), findsOneWidget);
  });

  testWidgets('« + » asks « Un avis » or « Un commentaire »: a comment has no rating, mine at the top', (tester) async {
    final comments = _FakeComments();
    await _pump(tester, comments, '/title/movie/550/comments');

    await _write(tester);
    // No card about spoilers (developer's request, 02/12/2026): the switch at the bottom.
    expect(find.textContaining('Évitez les spoilers.'), findsNothing);
    // A comment: no rating.
    expect(find.byType(RatingStars), findsNothing);
    // Nothing written: « Publier » does nothing.
    await tester.tap(_confirm('Publier'));
    await tester.pump();
    expect(comments.calls.where((c) => c.startsWith('add')), isEmpty);

    await tester.enterText(find.byType(TextField), 'Revu hier soir.');
    await tester.tap(find.bySemanticsLabel(RegExp('^Contient des spoilers')));
    await tester.pump();
    await tester.tap(_confirm('Publier'));
    await tester.pumpAndSettle();
    expect(comments.calls.last, 'add - Revu hier soir. (spoilers)');
    // Back on the comments, mine first.
    expect(find.text('Revu hier soir.'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Revu hier soir.')).dy,
      lessThan(tester.getTopLeft(find.text('Le twist final, quel choc.')).dy),
    );
  });

  testWidgets('« Un avis »: mine is edited (one per member and title), not written again', (tester) async {
    final comments = _FakeComments();
    await _pump(tester, comments, '/title/movie/550/comments');

    await _write(tester, review: true);
    expect(comments.calls.last, 'my-review');
    // My review, its text and stars.
    expect(find.text('Un classique.'), findsOneWidget);
    expect(find.text('Votre note : 3/5'), findsOneWidget);
    expect(_confirm('Enregistrer'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Un chef-d’œuvre.');
    await tester.pump();
    await tester.tap(_confirm('Enregistrer'));
    await tester.pumpAndSettle();
    expect(comments.calls.last, 'update 2 Un chef-d’œuvre. (rating 6.0)');
    expect(comments.calls.where((c) => c.startsWith('add')), isEmpty);
    // In its place: no second review.
    expect(find.text('Un chef-d’œuvre.'), findsOneWidget);
    expect(find.text('Un classique.'), findsNothing);

    // Without one: a review needs its rating.
    comments.top = comments.top.where((c) => !c.isMine).toList();
    await _write(tester, review: true);
    expect(find.text('Votre note'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Revu.');
    await tester.pump();
    await tester.tap(_confirm('Publier'));
    await tester.pump();
    expect(comments.calls.where((c) => c.startsWith('add')), isEmpty);
    await tester.tap(find.descendant(of: find.byType(RatingStars), matching: find.byType(StarRow)));
    await tester.pump();
    expect(find.text('Votre note : 2,5/5'), findsOneWidget);
    await tester.tap(_confirm('Publier'));
    await tester.pumpAndSettle();
    expect(comments.calls.last, 'add - Revu. (rating 5.0)');
  });

  testWidgets('« @le » offers the accounts to mention; a mention is green and opens the member', (tester) async {
    final comments = _FakeComments();
    await _pump(tester, comments, '/title/movie/550/comments');

    await _write(tester);
    await tester.enterText(find.byType(TextField), 'Vu avec @le');
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel(RegExp('^Mentionner Léa, @lea')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'Vu avec @lea ');
    expect(find.bySemanticsLabel(RegExp('^Mentionner Léa, @lea')), findsNothing);
  });

  testWidgets('leaving a draft asks « Abandonner le commentaire ? »; a GIF alone can be published', (tester) async {
    final comments = _FakeComments();
    await _pump(tester, comments, '/title/movie/550/comments');

    await _write(tester);
    await tester.enterText(find.byType(TextField), 'Brouillon');
    await tester.tap(find.bySemanticsLabel('Fermer'));
    await tester.pumpAndSettle();
    expect(find.text('Abandonner le commentaire ?'), findsOneWidget);
    expect(find.text('Votre brouillon et vos pièces jointes seront perdus.'), findsOneWidget);
    await tester.tap(find.text('Continuer à écrire'));
    await tester.pumpAndSettle();
    expect(find.text('Brouillon'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Fermer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Abandonner'));
    await tester.pumpAndSettle();
    expect(find.text('Le twist final, quel choc.'), findsOneWidget);
    expect(comments.calls.where((c) => c.startsWith('add')), isEmpty);

    // A GIF of GIPHY, chosen on its page.
    await _write(tester);
    await tester.tap(find.bySemanticsLabel(RegExp('^Ajouter un GIF')));
    await tester.pumpAndSettle();
    expect(comments.calls.last, 'gifs "" 1');
    expect(find.text('Powered by GIPHY'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('GIF : Swing'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('Retirer le GIF')), findsOneWidget);
    await tester.tap(_confirm('Publier'));
    await tester.pumpAndSettle();
    expect(comments.calls.last, contains('(gif swing1)'));
  });

  testWidgets('« Mes avis »: comments, J’aime and views; filters and sort at the top right', (tester) async {
    final comments = _FakeComments();
    await _pump(tester, comments, '/reviews');

    // « Le twist final, quel choc. »: 1 reply, 3 J'aime, 0 views.
    expect(
      find.bySemanticsLabel(RegExp('Le twist final, quel choc\\., 1 commentaire, 3 J’aime, 0 vue')),
      findsOneWidget,
    );

    await tester.tap(find.bySemanticsLabel(RegExp('^Trier')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Les plus aimés'));
    await tester.pumpAndSettle();
    expect(comments.calls.last, 'reviews {sort: likes}');

    await tester.tap(find.bySemanticsLabel('Filtrer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Genre : Tous'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Drame'));
    await tester.pumpAndSettle();
    expect(comments.calls.last, 'reviews {genre: Drame, sort: likes}');

    // Still open, with the new value: the type next.
    expect(find.text('Genre : Drame'), findsOneWidget);
    await tester.tap(find.text('Type : Tout'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Séries').last);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();

    expect(comments.calls.last, 'reviews {type: tv, genre: Drame, sort: likes}');
    expect(find.bySemanticsLabel('Filtrer, filtres actifs'), findsOneWidget);
    expect(find.text('Aucun résultat'), findsOneWidget);
  });

  testWidgets('« … »: hide, report or block the author of a comment; mine: delete', (tester) async {
    final comments = _FakeComments();
    await _pump(tester, comments, '/title/movie/550/comments');

    await tester.tap(find.bySemanticsLabel('Options du commentaire').first);
    await tester.pumpAndSettle();
    expect(find.text('Masquer le commentaire'), findsOneWidget);
    expect(find.text('Signaler'), findsOneWidget);
    expect(find.text('Bloquer l’utilisateur'), findsOneWidget);
    expect(find.text('Supprimer le commentaire'), findsNothing);
    await tester.tap(find.text('Masquer le commentaire'));
    await tester.pumpAndSettle();
    expect(comments.calls.last, 'hide 1');
    expect(find.text('Le twist final, quel choc.'), findsNothing);

    // Mine (« Un classique. ») is now the first.
    await tester.tap(find.bySemanticsLabel('Options du commentaire').first);
    await tester.pumpAndSettle();
    expect(find.text('Supprimer le commentaire'), findsOneWidget);
    expect(find.text('Modifier mon avis'), findsOneWidget);
    expect(find.text('Masquer le commentaire'), findsNothing);
  });

  testWidgets('a press opens the conversation; « Répondre à … » opens the page to write the reply', (tester) async {
    final comments = _FakeComments();
    await _pump(tester, comments, '/title/movie/550/comments');

    // The number of replies and of views (developer's request, 09/12/2026).
    Finder labelled(String label) =>
        find.byWidgetPredicate((w) => w is VxFocusable && w.semanticLabel == label);
    expect(labelled('Répondre, 1 réponse'), findsOneWidget);
    expect(labelled('0 vue'), findsWidgets);
    // « 0 » written too: no J'aime, no reply, no view yet (developer's request, 09/12/2026).
    expect(labelled('J’aime, 0 J’aime'), findsWidgets);
    expect(labelled('Répondre, 0 réponse'), findsWidgets);
    expect(find.text('0'), findsWidgets);
    await tester.tap(find.text('Le twist final, quel choc.'));
    await tester.pumpAndSettle();
    expect(comments.calls, containsAllInOrder(['thread 1', 'replies 1']));
    // From the thread: every comment and review of the title, and its page.
    expect(labelled('Commentaires et avis'), findsOneWidget);
    expect(labelled('Voir la fiche'), findsOneWidget);
    // No title's name nor « 1 réponse » on the page (developer's request, 07/12/2026).
    expect(find.text('Sur Fight Club'), findsNothing);
    expect(find.text('1 réponse'), findsNothing);
    expect(find.text('Je ne l’avais pas vu venir.'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel(RegExp('^Répondre à Max')));
    await tester.pumpAndSettle();
    expect(find.text('En réponse à @max'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Moi non plus.');
    await tester.pump();
    await tester.tap(_confirm('Publier'));
    await tester.pumpAndSettle();
    expect(comments.calls.last, 'add 1 Moi non plus.');
    expect(find.text('Moi non plus.'), findsOneWidget);
  });

  testWidgets('a reply shows the comment it answers above it', (tester) async {
    final comments = _FakeComments();
    await _pump(tester, comments, '/comments/3');

    expect(comments.calls, containsAllInOrder(['thread 3', 'replies 3']));
    final answered = find.text('Le twist final, quel choc.');
    final reply = find.text('Je ne l’avais pas vu venir.');
    expect(answered, findsOneWidget);
    expect(tester.getTopLeft(answered).dy, lessThan(tester.getTopLeft(reply).dy));
    expect(find.text('Aucune réponse'), findsNothing);
  });
}

/// The round « ✓ » of the page for writing (« Publier », « Enregistrer »).
Finder _confirm(String label) => find.byWidgetPredicate((widget) => widget is VxConfirmButton && widget.label == label);
