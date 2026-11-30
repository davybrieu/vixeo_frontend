import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:vixeo/core/api/api_client.dart';
import 'package:vixeo/core/theme.dart';
import 'package:vixeo/features/auth/models.dart';
import 'package:vixeo/features/auth/session.dart';
import 'package:vixeo/features/catalog/catalog_repository.dart' show TitleRef;
import 'package:vixeo/features/catalog/models.dart';
import 'package:vixeo/features/network/title_comments.dart';
import 'package:vixeo/features/network/title_comments_screen.dart';
import 'package:vixeo/features/notifications/inbox.dart';
import 'package:vixeo/features/social/social_repository.dart';

// Comments on a movie or a TV show, as on Twitter (vixeo_backend/docs/social.md).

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
}) => TitleComment(
  id: id,
  author: author,
  body: body,
  parentId: parent,
  likesCount: likes,
  repliesCount: replies,
  liked: liked,
  isMine: author.id == _lea.id,
  canDelete: author.id == _lea.id,
  title: _fightClub,
  titleName: 'Fight Club',
);

/// The API's comments, in memory.
class _FakeComments extends TitleCommentsRepository {
  _FakeComments() : super(ApiClient(token: () => null));

  final calls = <String>[];
  var top = <TitleComment>[
    _comment(1, _max, 'Le twist final, quel choc.', likes: 3, replies: 1),
    _comment(2, _lea, 'Un classique.'),
  ];
  var answers = <TitleComment>[_comment(3, _lea, 'Je ne l’avais pas vu venir.', parent: 1)];

  @override
  Future<TitleCommentPage> comments(TitleRef title, {bool popular = true, int page = 1}) async {
    calls.add('comments ${popular ? 'popular' : 'recent'} $page');
    return TitleCommentPage(comments: popular ? top : top.reversed.toList(), total: top.length);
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
    );
  }

  @override
  Future<TitleComment> add(TitleRef title, String body, {bool spoilers = false, int? parentId}) async {
    calls.add('add ${parentId ?? '-'} $body${spoilers ? ' (spoilers)' : ''}');
    return _comment(9, _lea, body, parent: parentId);
  }

  @override
  Future<({bool liked, int likesCount})> like(int id, {required bool liked}) async {
    calls.add('${liked ? 'like' : 'unlike'} $id');
    final likes = top.firstWhere((c) => c.id == id).likesCount;
    return (liked: liked, likesCount: liked ? likes + 1 : likes);
  }
}

Future<void> _pump(WidgetTester tester, _FakeComments comments, String location) async {
  tester.view.physicalSize = const Size(430, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: location,
    routes: [
      GoRoute(
        path: '/titre/:type/:id/commentaires',
        builder: (_, state) => TitleCommentsScreen(
          type: MediaType.parse(state.pathParameters['type']),
          id: int.parse(state.pathParameters['id']!),
          title: state.uri.queryParameters['titre'],
        ),
      ),
      GoRoute(
        path: '/commentaires/:id',
        builder: (_, state) => CommentThreadScreen(id: int.parse(state.pathParameters['id']!)),
      ),
      GoRoute(path: '/titre/:type/:id', builder: (_, state) => Text('Fiche ${state.pathParameters['id']}')),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sessionProvider.overrideWith(_Signed.new),
        titleCommentsRepositoryProvider.overrideWithValue(comments),
      ],
      child: MaterialApp.router(theme: buildVixeoTheme(), routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('reads a comment on a title, a page of them and a notification about one', () {
    final comment = TitleComment.fromJson({
      'id': 4,
      'parent_id': 1,
      'author': {'id': 2, 'username': 'max', 'name': 'Max'},
      'body': 'Quel final.',
      'contains_spoilers': true,
      'created_at': '2026-11-30T10:00:00+00:00',
      'likes_count': 2,
      'replies_count': 1,
      'liked': true,
      'is_mine': false,
      'can_delete': false,
      'title': {'type': 'tv', 'id': 1399, 'title': 'Game of Thrones'},
    });
    expect((comment.id, comment.parentId, comment.author.username), (4, 1, 'max'));
    expect((comment.spoilers, comment.likesCount, comment.repliesCount, comment.liked), (true, 2, 1, true));
    expect(comment.title, (type: MediaType.tv, id: 1399));
    expect(comment.titleName, 'Game of Thrones');
    expect(comment.copyWith(liked: false, likesCount: 1).likesCount, 1);

    final page = TitleCommentPage.fromJson({
      'data': [
        {'id': 1, 'author': {'id': 2, 'username': 'max'}, 'body': 'a', 'title': {'type': 'movie', 'id': 550}},
      ],
      'meta': {'current_page': 1, 'last_page': 3, 'total': 41},
    });
    expect((page.comments.length, page.hasMore, page.total), (1, true, 41));

    final reply = Activity.fromJson({
      'id': 8,
      'type': 'title_comment_reply',
      'actor': {'id': 2, 'username': 'max', 'name': 'Max'},
      'title_comment': {'id': 12, 'type': 'movie', 'tmdb_id': 550, 'title': 'Fight Club', 'body': 'Tellement d’accord.', 'contains_spoilers': false},
    });
    expect(reply.type, ActivityType.titleCommentReply);
    expect(reply.message, 'a répondu à votre commentaire sur Fight Club : « Tellement d’accord. »');
    // Its thread opens.
    expect(reply.path, '/commentaires/12');
    final like = Activity.fromJson({
      'id': 9,
      'type': 'title_comment_like',
      'actor': {'id': 2, 'username': 'max', 'name': 'Max'},
      'title_comment': {'id': 4, 'type': 'movie', 'tmdb_id': 550, 'title': 'Fight Club', 'body': 'Un classique.'},
    });
    expect(like.message, 'aime votre commentaire sur Fight Club.');
    expect(like.path, '/commentaires/4');
  });

  testWidgets('« Commentaires » of a title: write one, like one, sort them', (tester) async {
    final comments = _FakeComments();
    await _pump(tester, comments, '/titre/movie/550/commentaires?titre=Fight%20Club');

    expect(find.text('Commentaires'), findsOneWidget);
    expect(find.text('Fight Club'), findsOneWidget);
    expect(find.text('Le twist final, quel choc.'), findsOneWidget);
    expect(find.text('Un classique.'), findsOneWidget);
    expect(comments.calls, ['comments popular 1']);

    // A J'aime, shown at once.
    await tester.tap(find.bySemanticsLabel(RegExp('^J’aime, 3 J’aime')));
    await tester.pumpAndSettle();
    expect(comments.calls.last, 'like 1');
    expect(find.bySemanticsLabel(RegExp('^Je n’aime plus, 4 J’aime')), findsOneWidget);

    // Mine, at the top.
    await tester.enterText(find.byType(TextField), 'Revu hier soir.');
    await tester.pump();
    await tester.tap(find.text('Publier'));
    await tester.pumpAndSettle();
    expect(comments.calls.last, 'add - Revu hier soir.');
    expect(
      tester.getTopLeft(find.text('Revu hier soir.')).dy,
      lessThan(tester.getTopLeft(find.text('Le twist final, quel choc.')).dy),
    );

    await tester.tap(find.text('Récents'));
    await tester.pumpAndSettle();
    expect(comments.calls.last, 'comments recent 1');
  });

  testWidgets('a press opens the conversation: what it answers, the comment, its replies, the field to answer', (
    tester,
  ) async {
    final comments = _FakeComments();
    await _pump(tester, comments, '/titre/movie/550/commentaires');

    await tester.tap(find.text('Le twist final, quel choc.'));
    await tester.pumpAndSettle();
    expect(comments.calls, containsAllInOrder(['thread 1', 'replies 1']));
    expect(find.text('Sur Fight Club'), findsOneWidget);
    expect(find.text('1 réponse'), findsOneWidget);
    expect(find.text('Je ne l’avais pas vu venir.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Moi non plus.');
    await tester.pump();
    await tester.tap(find.text('Publier'));
    await tester.pumpAndSettle();
    expect(comments.calls.last, 'add 1 Moi non plus.');
    expect(find.text('2 réponses'), findsOneWidget);
    expect(find.text('Moi non plus.'), findsOneWidget);
  });

  testWidgets('a reply shows the comment it answers above it', (tester) async {
    final comments = _FakeComments();
    await _pump(tester, comments, '/commentaires/3');

    expect(comments.calls, containsAllInOrder(['thread 3', 'replies 3']));
    final answered = find.text('Le twist final, quel choc.');
    final reply = find.text('Je ne l’avais pas vu venir.');
    expect(answered, findsOneWidget);
    expect(tester.getTopLeft(answered).dy, lessThan(tester.getTopLeft(reply).dy));
    expect(find.text('Aucune réponse'), findsOneWidget);
  });
}
