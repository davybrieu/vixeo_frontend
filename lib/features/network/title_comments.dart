// Comments on a movie or a TV show, as on Twitter (developer's request, 30/11/2026;
// vixeo_backend/docs/social.md): a member writes about the title, anyone answers any comment (a
// thread, as deep as people go), J'aime. The models and the API calls; the pages are in
// `title_comments_screen.dart`.
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../auth/session.dart';
import '../catalog/catalog_repository.dart' show TitleRef;
import '../catalog/models.dart';
import '../social/social_repository.dart';

/// A comment on a title, or a reply to another one ([parentId]).
@immutable
class TitleComment {
  const TitleComment({
    required this.id,
    required this.author,
    required this.body,
    required this.title,
    this.titleName,
    this.parentId,
    this.spoilers = false,
    this.createdAt,
    this.likesCount = 0,
    this.repliesCount = 0,
    this.liked = false,
    this.isMine = false,
    this.canDelete = false,
  });

  factory TitleComment.fromJson(Map<String, dynamic> json) {
    final title = json['title'] is Map<String, dynamic> ? json['title'] as Map<String, dynamic> : const {};
    return TitleComment(
      id: json['id'] as int,
      parentId: json['parent_id'] as int?,
      author: SocialProfile.fromJson((json['author'] as Map<String, dynamic>?) ?? const {'id': 0}),
      body: json['body'] as String? ?? '',
      spoilers: json['contains_spoilers'] as bool? ?? false,
      createdAt: DateTime.tryParse(json['created_at'] as String? ?? '')?.toLocal(),
      likesCount: json['likes_count'] as int? ?? 0,
      repliesCount: json['replies_count'] as int? ?? 0,
      liked: json['liked'] as bool? ?? false,
      isMine: json['is_mine'] as bool? ?? false,
      canDelete: json['can_delete'] as bool? ?? false,
      title: (type: MediaType.parse(title['type']), id: title['id'] as int? ?? 0),
      titleName: title['title'] as String?,
    );
  }

  final int id;

  /// The comment it answers; null: a comment on the title.
  final int? parentId;
  final SocialProfile author;
  final String body;
  final bool spoilers;
  final DateTime? createdAt;
  final int likesCount;
  final int repliesCount;

  /// The active profile likes it.
  final bool liked;
  final bool isMine;

  /// Its author only.
  final bool canDelete;

  /// The movie or show it is about.
  final TitleRef title;

  /// The title's name, when the API knows it.
  final String? titleName;

  TitleComment copyWith({bool? liked, int? likesCount, int? repliesCount}) => TitleComment(
    id: id,
    parentId: parentId,
    author: author,
    body: body,
    spoilers: spoilers,
    createdAt: createdAt,
    likesCount: likesCount ?? this.likesCount,
    repliesCount: repliesCount ?? this.repliesCount,
    liked: liked ?? this.liked,
    isMine: isMine,
    canDelete: canDelete,
    title: title,
    titleName: titleName,
  );
}

/// A page of comments (20): the comments of a title, or the replies to a comment.
@immutable
class TitleCommentPage {
  const TitleCommentPage({required this.comments, this.page = 1, this.lastPage = 1, this.total = 0});

  factory TitleCommentPage.fromJson(Map<String, dynamic> json) {
    final meta = json['meta'] is Map ? json['meta'] as Map : const {};
    final comments = [
      for (final c in (json['data'] as List? ?? const []).whereType<Map<String, dynamic>>()) TitleComment.fromJson(c),
    ];
    return TitleCommentPage(
      comments: comments,
      page: meta['current_page'] as int? ?? 1,
      lastPage: meta['last_page'] as int? ?? 1,
      total: meta['total'] as int? ?? comments.length,
    );
  }

  final List<TitleComment> comments;
  final int page;
  final int lastPage;

  /// Comments in all (every page).
  final int total;

  bool get hasMore => page < lastPage;
}

/// A comment, the comments it answers (the first one first) and its title.
typedef TitleCommentThread = ({TitleComment comment, List<TitleComment> ancestors, TitleRef title, String? titleName});

class TitleCommentsRepository {
  TitleCommentsRepository(this._api);

  final ApiClient _api;

  static String _of(TitleRef title) => '/social/titles/${title.type.name}/${title.id}/comments';

  /// The comments on [title] (not the replies): the most liked first ([popular]) or the most recent.
  Future<TitleCommentPage> comments(TitleRef title, {bool popular = true, int page = 1}) async =>
      TitleCommentPage.fromJson(
        await _api.get(_of(title), query: {'sort': popular ? 'popular' : 'recent', 'page': page}),
      );

  /// The replies to a comment, the oldest first.
  Future<TitleCommentPage> replies(int id, {int page = 1}) async =>
      TitleCommentPage.fromJson(await _api.get('/social/title-comments/$id/replies', query: {'page': page}));

  Future<TitleCommentThread> thread(int id) async {
    final json = await _api.get('/social/title-comments/$id');
    final comment = TitleComment.fromJson(json['data'] as Map<String, dynamic>);
    final title = json['title'] is Map<String, dynamic> ? json['title'] as Map<String, dynamic> : const {};
    return (
      comment: comment,
      ancestors: [
        for (final c in (json['ancestors'] as List? ?? const []).whereType<Map<String, dynamic>>())
          TitleComment.fromJson(c),
      ],
      title: comment.title,
      titleName: title['title'] as String? ?? comment.titleName,
    );
  }

  /// Comments [title], or answers [parentId].
  Future<TitleComment> add(TitleRef title, String body, {bool spoilers = false, int? parentId}) async =>
      TitleComment.fromJson(
        (await _api.post(
              _of(title),
              body: {'body': body, 'contains_spoilers': spoilers, 'parent_id': ?parentId},
            ))['data']
            as Map<String, dynamic>,
      );

  Future<void> delete(int id) => _api.delete('/social/title-comments/$id');

  Future<({bool liked, int likesCount})> like(int id, {required bool liked}) async {
    final json = liked
        ? await _api.put('/social/title-comments/$id/like')
        : await _api.delete('/social/title-comments/$id/like');
    return (liked: json['liked'] as bool? ?? liked, likesCount: json['likes_count'] as int? ?? 0);
  }
}

final titleCommentsRepositoryProvider = Provider<TitleCommentsRepository>(
  (ref) => TitleCommentsRepository(ref.read(apiClientProvider)),
);

/// The comment opened by `/commentaires/:id`, with what it answers.
final titleCommentThreadProvider = FutureProvider.autoDispose.family<TitleCommentThread, int>((ref, id) {
  // Another profile signed in: asked again.
  ref.watch(sessionProvider.select((s) => s.profile?.id));
  return ref.read(titleCommentsRepositoryProvider).thread(id);
});
