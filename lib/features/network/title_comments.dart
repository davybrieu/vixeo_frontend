// Comments on a movie or a TV show, or on a review, as on Twitter and Bingers (developer's
// requests, 30/11/2026 and 01/12/2026; vixeo_backend/docs/social.md): a member writes about the
// title or the review, with a photo or a GIF if they want; anyone answers any comment (a thread, as
// deep as people go) and likes it. A comment written in another language comes with its French
// translation. The models and the API calls; the pages are in `title_comments_screen.dart` and
// `comment_composer_screen.dart`.
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../auth/session.dart';
import '../catalog/catalog_repository.dart' show TitleRef;
import '../catalog/models.dart';
import '../social/social_repository.dart';

/// What comments are about: a movie or a show, or a review of one ([reviewId]; [title] is then
/// the reviewed title, the show of an episode).
@immutable
class CommentTarget {
  const CommentTarget.title(this.title) : reviewId = null;
  const CommentTarget.review(int this.reviewId, this.title);

  final TitleRef title;
  final int? reviewId;

  /// The API's comments of the target.
  String get path => reviewId != null
      ? '/social/reviews/$reviewId/comments'
      : '/social/titles/${title.type.name}/${title.id}/comments';

  @override
  bool operator ==(Object other) => other is CommentTarget && other.title == title && other.reviewId == reviewId;

  @override
  int get hashCode => Object.hash(title, reviewId);
}

/// The photo or the GIF of a comment, with its size (its place is kept before it loads).
@immutable
class CommentAttachment {
  const CommentAttachment({required this.url, required this.width, required this.height, this.isGif = false});

  static CommentAttachment? fromJson(Object? json) => switch (json) {
    {'url': final String url} && final Map<String, dynamic> a when url.isNotEmpty => CommentAttachment(
      url: url,
      width: a['width'] as int? ?? 0,
      height: a['height'] as int? ?? 0,
      isGif: a['kind'] == 'gif',
    ),
    _ => null,
  };

  final String url;
  final int width;
  final int height;

  /// A GIF of GIPHY (otherwise a photo).
  final bool isGif;

  /// Width over height, kept between a tall portrait and a wide landscape.
  double get aspectRatio => width <= 0 || height <= 0 ? 16 / 9 : (width / height).clamp(0.6, 2.4);
}

/// A comment on a title or a review, or a reply to another one ([parentId]).
@immutable
class TitleComment {
  const TitleComment({
    required this.id,
    required this.author,
    required this.body,
    required this.title,
    this.titleName,
    this.parentId,
    this.reviewId,
    this.spoilers = false,
    this.rating,
    this.createdAt,
    this.likesCount = 0,
    this.repliesCount = 0,
    this.viewsCount = 0,
    this.liked = false,
    this.isMine = false,
    this.canDelete = false,
    this.attachment,
    this.language,
    this.translation,
    this.shareUrl,
  });

  factory TitleComment.fromJson(Map<String, dynamic> json) {
    final title = json['title'] is Map<String, dynamic> ? json['title'] as Map<String, dynamic> : const {};
    return TitleComment(
      id: json['id'] as int,
      parentId: json['parent_id'] as int?,
      reviewId: json['review_id'] as int?,
      author: SocialProfile.fromJson((json['author'] as Map<String, dynamic>?) ?? const {'id': 0}),
      body: json['body'] as String? ?? '',
      spoilers: json['contains_spoilers'] as bool? ?? false,
      rating: (json['rating'] as num?)?.toDouble(),
      createdAt: DateTime.tryParse(json['created_at'] as String? ?? '')?.toLocal(),
      likesCount: json['likes_count'] as int? ?? 0,
      repliesCount: json['replies_count'] as int? ?? 0,
      viewsCount: json['views_count'] as int? ?? 0,
      liked: json['liked'] as bool? ?? false,
      isMine: json['is_mine'] as bool? ?? false,
      canDelete: json['can_delete'] as bool? ?? false,
      title: (type: MediaType.parse(title['type']), id: title['id'] as int? ?? 0),
      titleName: title['title'] as String?,
      attachment: CommentAttachment.fromJson(json['attachment']),
      language: json['language'] as String?,
      translation: json['translation'] as String?,
      shareUrl: json['share_url'] as String?,
    );
  }

  final int id;

  /// The comment it answers; null: a comment on the title or the review.
  final int? parentId;

  /// The review it is on; null: a comment on the title.
  final int? reviewId;
  final SocialProfile author;

  /// May be empty with a photo or a GIF.
  final String body;
  final bool spoilers;

  /// Its author's rating of the title, on 10 (shown on 5); null: a comment without a review
  /// (« Commentaires et avis », developer's request, 09/12/2026).
  final double? rating;
  final DateTime? createdAt;
  final int likesCount;
  final int repliesCount;

  /// Times others were shown it, as on Twitter (« vues »).
  final int viewsCount;

  /// The active profile likes it.
  final bool liked;
  final bool isMine;

  /// Its author, or the author of the review it is on.
  final bool canDelete;

  /// The movie or show it is about.
  final TitleRef title;

  /// The title's name, when the API knows it.
  final String? titleName;
  final CommentAttachment? attachment;

  /// The language it is written in (`en`…), when it isn't French and was translated.
  final String? language;

  /// Its text in French, when it is written in another language.
  final String? translation;

  /// Its page on vixeo.app (« Partager le lien »).
  final String? shareUrl;

  /// The comments it belongs to: those of its review, or of its title.
  CommentTarget get target => reviewId != null ? CommentTarget.review(reviewId!, title) : CommentTarget.title(title);

  bool get isTranslated => (translation ?? '').trim().isNotEmpty;

  /// The author's name, or « @pseudo » without one.
  String get authorName => author.name.trim().isEmpty ? '@${author.username}' : author.name;

  TitleComment copyWith({bool? liked, int? likesCount, int? repliesCount}) => TitleComment(
    id: id,
    parentId: parentId,
    reviewId: reviewId,
    author: author,
    body: body,
    spoilers: spoilers,
    rating: rating,
    createdAt: createdAt,
    likesCount: likesCount ?? this.likesCount,
    repliesCount: repliesCount ?? this.repliesCount,
    viewsCount: viewsCount,
    liked: liked ?? this.liked,
    isMine: isMine,
    canDelete: canDelete,
    title: title,
    titleName: titleName,
    attachment: attachment,
    language: language,
    translation: translation,
    shareUrl: shareUrl,
  );
}

/// French names of the languages DeepL detects, for « Traduit depuis l’anglais ».
const _languageNames = <String, String>{
  'ar': 'l’arabe',
  'bg': 'le bulgare',
  'cs': 'le tchèque',
  'da': 'le danois',
  'de': 'l’allemand',
  'el': 'le grec',
  'en': 'l’anglais',
  'es': 'l’espagnol',
  'et': 'l’estonien',
  'fi': 'le finnois',
  'he': 'l’hébreu',
  'hu': 'le hongrois',
  'id': 'l’indonésien',
  'it': 'l’italien',
  'ja': 'le japonais',
  'ko': 'le coréen',
  'lt': 'le lituanien',
  'lv': 'le letton',
  'nb': 'le norvégien',
  'nl': 'le néerlandais',
  'pl': 'le polonais',
  'pt': 'le portugais',
  'ro': 'le roumain',
  'ru': 'le russe',
  'sk': 'le slovaque',
  'sl': 'le slovène',
  'sv': 'le suédois',
  'th': 'le thaï',
  'tr': 'le turc',
  'uk': 'l’ukrainien',
  'vi': 'le vietnamien',
  'zh': 'le chinois',
};

/// « Traduit depuis l’anglais » (« Traduit » for a language without a name here).
String translatedFrom(String? language) {
  final name = _languageNames[(language ?? '').toLowerCase().split('-').first];
  return name == null ? 'Traduit' : 'Traduit depuis $name';
}

/// A page of comments (20): the comments of a title or a review, or the replies to a comment.
@immutable
class TitleCommentPage {
  const TitleCommentPage({
    required this.comments,
    this.page = 1,
    this.lastPage = 1,
    this.total = 0,
    this.genres = const [],
  });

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
      genres: [for (final g in (meta['genres'] as List? ?? const [])) if (g is String && g.isNotEmpty) g],
    );
  }

  final List<TitleComment> comments;
  final int page;
  final int lastPage;

  /// Comments in all (every page).
  final int total;

  /// « Mes avis »: the genres of all the member's reviews, to filter by.
  final List<String> genres;

  bool get hasMore => page < lastPage;
}

/// A comment, the comments it answers (the first one first), its title and, on a review, the
/// review's author.
typedef TitleCommentThread = ({
  TitleComment comment,
  List<TitleComment> ancestors,
  TitleRef title,
  String? titleName,
  SocialProfile? reviewAuthor,
});

/// A GIF of GIPHY, found by `GET /social/gifs`.
@immutable
class GiphyGif {
  const GiphyGif({
    required this.id,
    required this.url,
    required this.previewUrl,
    required this.width,
    required this.height,
    this.title = '',
  });

  factory GiphyGif.fromJson(Map<String, dynamic> json) => GiphyGif(
    id: json['id'] as String? ?? '',
    title: json['title'] as String? ?? '',
    url: json['url'] as String? ?? '',
    previewUrl: json['preview_url'] as String? ?? json['url'] as String? ?? '',
    width: json['width'] as int? ?? 0,
    height: json['height'] as int? ?? 0,
  );

  final String id;
  final String title;

  /// The image shown in a comment.
  final String url;

  /// A smaller one, for the grid of results.
  final String previewUrl;
  final int width;
  final int height;

  CommentAttachment get attachment => CommentAttachment(url: url, width: width, height: height, isGif: true);
}

/// A page of GIFs (24); [available] false when the server has no GIPHY key.
typedef GifPage = ({bool available, List<GiphyGif> gifs, bool hasMore});

/// A photo chosen for a comment, sent with it.
typedef CommentPhoto = ({Uint8List bytes, String filename});

/// How the comments are sorted: the most liked, the most recent, or by their rating (the best or
/// the worst first; only the comments with a review).
enum CommentSort {
  popular('popular', 'Populaires'),
  recent('recent', 'Récents'),
  bestRated('rating', 'Meilleures notes'),
  worstRated('rating_asc', 'Moins bonnes notes');

  const CommentSort(this.api, this.label);

  final String api;
  final String label;

  bool get byRating => this == bestRated || this == worstRated;
}

/// « Commentaires et avis »: the comments with a rating (a review) or without; null: both, by
/// default (developer's request, 09/12/2026).
enum CommentReviews {
  withReview('with', 'Avec avis'),
  withoutReview('without', 'Sans avis');

  const CommentReviews(this.api, this.label);

  final String api;
  final String label;
}

class TitleCommentsRepository {
  TitleCommentsRepository(this._api);

  final ApiClient _api;

  /// The comments of [target] (not the replies), sorted by [sort]; [following]: only those of the
  /// profiles followed, and mine (« Abonnements »); [reviews]: only those with a rating (at least
  /// [minRating], on 10) or without.
  Future<TitleCommentPage> comments(
    CommentTarget target, {
    CommentSort sort = CommentSort.popular,
    bool following = false,
    CommentReviews? reviews,
    double? minRating,
    int page = 1,
  }) async => TitleCommentPage.fromJson(
    await _api.get(
      target.path,
      query: {
        'sort': sort.api,
        if (following) 'filter': 'following',
        'reviews': ?reviews?.api,
        if (reviews == CommentReviews.withReview && minRating != null) 'min_rating': minRating,
        'page': page,
      },
    ),
  );

  /// A member's reviews (« Commentaires et avis »): its comments on titles with a rating, the most
  /// recent first.
  Future<TitleCommentPage> memberReviews(
    String username, {
    int page = 1,
    ReviewFilters filters = const ReviewFilters(),
  }) async => TitleCommentPage.fromJson(
    await _api.get(
      '/social/profiles/${Uri.encodeComponent(username)}/title-reviews',
      query: {'page': page, ...filters.query},
    ),
  );

  /// The replies to a comment, the oldest first.
  Future<TitleCommentPage> replies(int id, {int page = 1}) async =>
      TitleCommentPage.fromJson(await _api.get('/social/title-comments/$id/replies', query: {'page': page}));

  Future<TitleCommentThread> thread(int id) async {
    final json = await _api.get('/social/title-comments/$id');
    final comment = TitleComment.fromJson(json['data'] as Map<String, dynamic>);
    final title = json['title'] is Map<String, dynamic> ? json['title'] as Map<String, dynamic> : const {};
    final review = json['review'] is Map<String, dynamic> ? json['review'] as Map<String, dynamic> : null;
    return (
      comment: comment,
      ancestors: [
        for (final c in (json['ancestors'] as List? ?? const []).whereType<Map<String, dynamic>>())
          TitleComment.fromJson(c),
      ],
      title: comment.title,
      titleName: title['title'] as String? ?? comment.titleName,
      reviewAuthor: review?['author'] is Map<String, dynamic>
          ? SocialProfile.fromJson(review!['author'] as Map<String, dynamic>)
          : null,
    );
  }

  /// Comments [target], or answers [parentId]; with a [photo] or a GIF ([gifId]); with a [rating]
  /// (on 10, a comment on the title only): also my review's rating.
  Future<TitleComment> add(
    CommentTarget target,
    String body, {
    bool spoilers = false,
    double? rating,
    int? parentId,
    CommentPhoto? photo,
    String? gifId,
  }) async {
    final Map<String, dynamic> json;
    if (photo != null) {
      json = await _api.upload(
        target.path,
        stream: () => Stream.value(photo.bytes),
        length: photo.bytes.length,
        filename: photo.filename,
        field: 'photo',
        fields: {
          'body': body,
          'contains_spoilers': spoilers ? '1' : '0',
          'parent_id': ?parentId?.toString(),
          'rating': ?rating?.toString(),
        },
      );
    } else {
      json = await _api.post(
        target.path,
        body: {
          'body': body,
          'contains_spoilers': spoilers,
          'parent_id': ?parentId,
          'gif_id': ?gifId,
          'rating': ?rating,
        },
      );
    }
    return TitleComment.fromJson(json['data'] as Map<String, dynamic>);
  }

  /// My review of [title] (my comment on it with a rating: one per member and title), or null.
  Future<TitleComment?> myReview(TitleRef title) async {
    final json = await _api.get('/social/titles/${title.type.name}/${title.id}/my-review');
    final data = json['data'];
    return data is Map<String, dynamic> ? TitleComment.fromJson(data) : null;
  }

  /// Edits my comment [id] (developer's request, 09/12/2026: a review is edited, not written again):
  /// its text, spoilers and [rating] (on 10; null: none), its photo or GIF removed or replaced by a GIF.
  Future<TitleComment> update(
    int id,
    String body, {
    bool spoilers = false,
    double? rating,
    bool removeAttachment = false,
    String? gifId,
  }) async {
    final json = await _api.put(
      '/social/title-comments/$id',
      body: {
        'body': body,
        'contains_spoilers': spoilers,
        'rating': rating,
        'remove_attachment': removeAttachment,
        'gif_id': ?gifId,
      },
    );
    return TitleComment.fromJson(json['data'] as Map<String, dynamic>);
  }

  Future<void> delete(int id) => _api.delete('/social/title-comments/$id');

  Future<({bool liked, int likesCount})> like(int id, {required bool liked}) async {
    final json = liked
        ? await _api.put('/social/title-comments/$id/like')
        : await _api.delete('/social/title-comments/$id/like');
    return (liked: json['liked'] as bool? ?? liked, likesCount: json['likes_count'] as int? ?? 0);
  }

  /// « Masquer le commentaire »: no longer shown to me ([hidden] false: shown again).
  Future<void> hide(int id, {bool hidden = true}) => hidden
      ? _api.put('/social/title-comments/$id/hide')
      : _api.delete('/social/title-comments/$id/hide');

  /// GIFs of GIPHY for [query] (the trending ones without), 24 per page.
  Future<GifPage> gifs(String query, {int page = 1}) async {
    final json = await _api.get('/social/gifs', query: {if (query.trim().isNotEmpty) 'q': query.trim(), 'page': page});
    final meta = json['meta'] is Map ? json['meta'] as Map : const {};
    return (
      available: json['available'] as bool? ?? false,
      gifs: [
        for (final g in (json['data'] as List? ?? const []).whereType<Map<String, dynamic>>())
          if (GiphyGif.fromJson(g) case final gif when gif.id.isNotEmpty && gif.url.isNotEmpty) gif,
      ],
      hasMore: meta['has_more'] as bool? ?? false,
    );
  }
}

final titleCommentsRepositoryProvider = Provider<TitleCommentsRepository>(
  (ref) => TitleCommentsRepository(ref.read(apiClientProvider)),
);

/// The comment opened by `/comments/:id`, with what it answers.
final titleCommentThreadProvider = FutureProvider.autoDispose.family<TitleCommentThread, int>((ref, id) {
  // Another profile signed in: asked again.
  ref.watch(sessionProvider.select((s) => s.profile?.id));
  return ref.read(titleCommentsRepositoryProvider).thread(id);
});

/// A page of a member's reviews (its rated comments), 20 at a time.
/// A page of a member's reviews: (username, page, filters).
final memberReviewsProvider = FutureProvider.autoDispose.family<TitleCommentPage, (String, int, ReviewFilters)>((
  ref,
  key,
) {
  ref.watch(sessionProvider.select((s) => s.profile?.id));
  return ref.read(titleCommentsRepositoryProvider).memberReviews(key.$1, page: key.$2, filters: key.$3);
});

/// How « Mes avis » is sorted (developer's request, 09/12/2026).
enum ReviewSort {
  recent('recent', 'Avis les plus récents'),
  oldest('oldest', 'Avis les plus anciens'),
  bestRated('rating', 'Meilleures notes'),
  worstRated('rating_asc', 'Moins bonnes notes'),
  newestTitles('year', 'Sortis récemment'),
  oldestTitles('year_asc', 'Sortis il y a longtemps'),
  comments('comments', 'Les plus commentés'),
  likes('likes', 'Les plus aimés'),
  views('views', 'Les plus vus');

  const ReviewSort(this.api, this.label);

  final String api;
  final String label;
}

/// « Mes avis » filtered (developer's request, 09/12/2026): movies or shows, a genre, the rating
/// (on 10) and the title's years, and sorted.
@immutable
class ReviewFilters {
  const ReviewFilters({
    this.type,
    this.genre,
    this.minRating,
    this.maxRating,
    this.yearFrom,
    this.yearTo,
    this.sort = ReviewSort.recent,
  });

  final MediaType? type;
  final String? genre;
  final double? minRating;
  final double? maxRating;
  final int? yearFrom;
  final int? yearTo;
  final ReviewSort sort;

  /// Something narrows the list (the sort aside).
  bool get filtered =>
      type != null || genre != null || minRating != null || maxRating != null || yearFrom != null || yearTo != null;

  Map<String, Object> get query => {
    'type': ?type?.name,
    'genre': ?genre,
    'min_rating': ?minRating,
    'max_rating': ?maxRating,
    'year_from': ?yearFrom,
    'year_to': ?yearTo,
    if (sort != ReviewSort.recent) 'sort': sort.api,
  };

  ReviewFilters copyWith({
    (MediaType?,)? type,
    (String?,)? genre,
    (double?, double?)? rating,
    (int?, int?)? years,
    ReviewSort? sort,
  }) => ReviewFilters(
    type: type == null ? this.type : type.$1,
    genre: genre == null ? this.genre : genre.$1,
    minRating: rating == null ? minRating : rating.$1,
    maxRating: rating == null ? maxRating : rating.$2,
    yearFrom: years == null ? yearFrom : years.$1,
    yearTo: years == null ? yearTo : years.$2,
    sort: sort ?? this.sort,
  );

  @override
  bool operator ==(Object other) =>
      other is ReviewFilters &&
      other.type == type &&
      other.genre == genre &&
      other.minRating == minRating &&
      other.maxRating == maxRating &&
      other.yearFrom == yearFrom &&
      other.yearTo == yearTo &&
      other.sort == sort;

  @override
  int get hashCode => Object.hash(type, genre, minRating, maxRating, yearFrom, yearTo, sort);
}
