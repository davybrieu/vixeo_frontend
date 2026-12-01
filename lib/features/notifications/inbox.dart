import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../auth/session.dart';
import '../social/social_repository.dart';
import '../tmdb/review_screen.dart';
import '../tmdb/tmdb.dart';

// The « Notifications » page (`/notifications`, a destination of the navigation; developer's
// request, 21/11/2026): what other members did for the active profile, its follow requests and
// the next episodes of its « À voir » shows. API: vixeo_backend/docs/social.md.

/// What another member did.
enum ActivityType {
  follow('follow'),
  followRequest('follow_request'),
  followAccepted('follow_accepted'),
  reviewLike('review_like'),
  reviewComment('review_comment'),
  listLike('list_like'),
  listComment('list_comment'),

  /// A reply to my comment on a title, or a J'aime on it (title_comments.dart).
  titleCommentReply('title_comment_reply'),
  titleCommentLike('title_comment_like'),

  /// The profile mentioned (« @lea ») in a comment (developer's request, 02/12/2026).
  titleCommentMention('title_comment_mention'),

  /// A decision of the moderation about my content or my report (vixeo_backend/docs/moderation.md).
  moderation('moderation'),

  /// A type this app doesn't know (a newer API): not shown.
  unknown('');

  const ActivityType(this.key);

  final String key;

  static ActivityType parse(Object? value) =>
      values.firstWhere((type) => type != unknown && type.key == value, orElse: () => unknown);
}

/// One notification: who, what, when, read or not.
class Activity {
  const Activity({
    required this.id,
    required this.type,
    required this.actor,
    this.createdAt,
    this.read = false,
    this.review,
    this.list,
    this.comment,
    this.titleComment,
    this.text,
  });

  factory Activity.fromJson(Map<String, dynamic> json) => Activity(
    id: json['id'] as int,
    type: ActivityType.parse(json['type']),
    actor: SocialProfile.fromJson((json['actor'] as Map<String, dynamic>?) ?? const {'id': 0}),
    createdAt: DateTime.tryParse(json['created_at'] as String? ?? '')?.toLocal(),
    read: json['read'] as bool? ?? false,
    review: switch (json['review']) {
      final Map<String, dynamic> review => RatedItem.fromJson(review),
      _ => null,
    },
    list: switch (json['list']) {
      {'id': final int id, 'title': final String title} => (id: id, title: title),
      _ => null,
    },
    comment: switch (json['comment'] ?? json['title_comment']) {
      {'body': final String body} && final Map<String, dynamic> comment => (
        // A photo or a GIF alone: « Photo », « GIF ».
        body: body.trim().isNotEmpty
            ? body
            : switch (comment['attachment']) {
                'photo' => 'Photo',
                'gif' => 'GIF',
                _ => body,
              },
        spoilers: comment['contains_spoilers'] as bool? ?? false,
      ),
      _ => null,
    },
    titleComment: switch (json['title_comment']) {
      {'id': final int id} && final Map<String, dynamic> comment => (id: id, title: comment['title'] as String?),
      _ => null,
    },
    text: json['text'] as String?,
  );

  final int id;
  final ActivityType type;
  final SocialProfile actor;
  final DateTime? createdAt;
  final bool read;

  /// My review liked or commented ([ActivityType.reviewLike], [ActivityType.reviewComment]).
  final RatedItem? review;

  /// My list liked or commented.
  final ({int id, String title})? list;

  /// The comment (its beginning), hidden when it has spoilers.
  final ({String body, bool spoilers})? comment;

  /// The comment on a title or a review whose thread opens: the reply, my comment liked, a comment
  /// on my review; with the title.
  final ({int id, String? title})? titleComment;

  /// The sentence of the moderation.
  final String? text;

  /// Who it comes from: the member, or « Modération ».
  String get actorName => type == ActivityType.moderation
      ? 'Modération'
      : actor.name.trim().isEmpty
      ? '@${actor.username}'
      : actor.name;

  String get _said => switch (comment) {
    (body: final body, spoilers: false) when body.trim().isNotEmpty => ' : « ${body.trim()} »',
    _ => '.',
  };

  /// After the member's name: "vous suit.", "aime votre avis sur Dune."…
  String get message => switch (type) {
    ActivityType.follow => 'vous suit.',
    ActivityType.followRequest => 'demande à vous suivre.',
    ActivityType.followAccepted => 'a accepté votre demande d’abonnement.',
    ActivityType.reviewLike => 'aime votre avis sur ${review?.label ?? 'un titre'}.',
    ActivityType.reviewComment => 'a commenté votre avis sur ${review?.label ?? 'un titre'}$_said',
    ActivityType.listLike => 'aime votre liste « ${list?.title ?? ''} ».',
    ActivityType.listComment => 'a commenté votre liste « ${list?.title ?? ''} »$_said',
    ActivityType.titleCommentReply =>
      'a répondu à votre commentaire sur ${titleComment?.title ?? 'un titre'}$_said',
    ActivityType.titleCommentLike => 'aime votre commentaire sur ${titleComment?.title ?? 'un titre'}.',
    ActivityType.titleCommentMention =>
      'vous a mentionné dans un commentaire sur ${titleComment?.title ?? 'un titre'}$_said',
    ActivityType.moderation => text ?? '',
    ActivityType.unknown => '',
  };

  /// The page a press opens: my review (with its comments), my list, otherwise the member's page.
  String get path => switch (type) {
    // A comment on my review: its thread (the review's comments since 01/12/2026).
    ActivityType.reviewComment when titleComment != null => '/comments/${titleComment!.id}',
    ActivityType.reviewLike || ActivityType.reviewComment when review != null =>
      review!.reviewId != null ? '/reviews/${review!.reviewId}' : ReviewScreen.location(review!.target),
    ActivityType.listLike || ActivityType.listComment when list != null => '/lists/${list!.id}',
    ActivityType.titleCommentReply ||
        ActivityType.titleCommentLike ||
        ActivityType.titleCommentMention when titleComment != null =>
      '/comments/${titleComment!.id}',
    ActivityType.moderation => '/notifications',
    _ => '/member/${Uri.encodeComponent(actor.username)}',
  };
}

/// A page of notifications.
class ActivityPage {
  const ActivityPage({required this.items, required this.currentPage, required this.lastPage, this.unreadCount});

  final List<Activity> items;
  final int currentPage;
  final int lastPage;
  final int? unreadCount;
}

/// The next (or a recent) episode of a « À voir » show.
class ShowEpisode {
  const ShowEpisode({
    required this.showId,
    required this.showName,
    required this.availableAt,
    this.posterUrl,
    this.backdropUrl,
    this.seasonNumber,
    this.episodeNumber,
    this.name,
    this.stillUrl,
  });

  static ShowEpisode? fromJson(Map<String, dynamic> json) {
    final show = json['show'];
    final at = DateTime.tryParse(json['available_at'] as String? ?? '');
    if (show is! Map<String, dynamic> || show['id'] is! int || at == null) return null;
    return ShowEpisode(
      showId: show['id'] as int,
      showName: show['name'] as String? ?? '',
      posterUrl: show['poster_url'] as String?,
      backdropUrl: show['backdrop_url'] as String?,
      seasonNumber: json['season_number'] as int?,
      episodeNumber: json['episode_number'] as int?,
      name: json['name'] as String?,
      stillUrl: json['still_url'] as String?,
      availableAt: at.toLocal(),
    );
  }

  final int showId;
  final String showName;
  final String? posterUrl;
  final String? backdropUrl;
  final int? seasonNumber;
  final int? episodeNumber;
  final String? name;
  final String? stillUrl;

  /// When it is (or was) out here: an estimate made not to be early.
  final DateTime availableAt;

  /// "Saison 2, épisode 5 · Le Retour".
  String get label => [
    if (seasonNumber != null && episodeNumber != null) 'Saison $seasonNumber, épisode $episodeNumber',
    if (name?.trim().isNotEmpty == true) name!.trim(),
  ].join(' · ');
}

/// The next episodes of the « À voir » shows (the soonest first) and those out this week.
class EpisodeCalendar {
  const EpisodeCalendar({this.upcoming = const [], this.recent = const []});

  final List<ShowEpisode> upcoming;
  final List<ShowEpisode> recent;
}

class InboxRepository {
  InboxRepository(this._api);

  final ApiClient _api;

  Future<ActivityPage> activity({int page = 1}) async {
    final json = await _api.get('/notifications', query: {'page': page});
    final meta = json['meta'] as Map<String, dynamic>? ?? const {};
    return ActivityPage(
      items: [
        for (final item in (json['data'] as List? ?? const []).whereType<Map<String, dynamic>>())
          Activity.fromJson(item),
      ],
      currentPage: meta['current_page'] as int? ?? page,
      lastPage: meta['last_page'] as int? ?? page,
      unreadCount: json['unread_count'] as int?,
    );
  }

  /// The badge of the navigation.
  Future<int> unreadCount() async {
    final json = await _api.get('/notifications/count');
    return json['unread_count'] as int? ?? 0;
  }

  /// Every notification read (the page was opened).
  Future<void> markRead() => _api.post('/notifications/read');

  Future<EpisodeCalendar> episodes() async {
    final json = await _api.get('/notifications/episodes');
    List<ShowEpisode> list(Object? value) => [
      if (value is List)
        for (final item in value.whereType<Map<String, dynamic>>()) ?ShowEpisode.fromJson(item),
    ];
    return EpisodeCalendar(upcoming: list(json['upcoming']), recent: list(json['recent']));
  }
}

final inboxRepositoryProvider = Provider<InboxRepository>((ref) => InboxRepository(ref.read(apiClientProvider)));

/// The page and its badge exist for every signed-in account.
bool socialAvailable(SessionState session) => session.isSignedIn && session.profile != null;

/// Unread notifications: the badge of « Notifications » in the navigation. Read again when the
/// navigation is shown or changes page (30 s at most between two), when the app comes back to the
/// foreground and when a push of the `social` channel arrives; 0 once the page is opened.
final unreadNotificationsProvider = NotifierProvider<UnreadNotifications, int>(UnreadNotifications.new);

class UnreadNotifications extends Notifier<int> {
  DateTime? _readAt;

  /// Shortest time between two readings, unless forced.
  static const minInterval = Duration(seconds: 30);

  @override
  int build() {
    ref.watch(sessionProvider.select((s) => (s.status, s.profile?.id)));
    _readAt = null;
    return 0;
  }

  Future<void> refresh({bool force = false}) async {
    if (!socialAvailable(ref.read(sessionProvider))) return;
    final now = DateTime.now();
    final last = _readAt;
    if (!force && last != null && now.difference(last) < minInterval) return;
    _readAt = now;
    try {
      final count = await ref.read(inboxRepositoryProvider).unreadCount();
      if (ref.mounted) state = count;
    } catch (_) {
      // Offline, server down: the badge stays as it was.
    }
  }

  /// Everything read (the page was opened).
  void clear() => state = 0;
}

/// Follow requests waiting for the active profile (a private account).
final followRequestsProvider = FutureProvider.autoDispose<List<SocialProfile>>((ref) async {
  if (!socialAvailable(ref.watch(sessionProvider))) return const [];
  return ref.read(socialRepositoryProvider).requests();
});

/// The next episodes of the active profile's « À voir » shows.
final episodeCalendarProvider = FutureProvider.autoDispose<EpisodeCalendar>((ref) async {
  if (!socialAvailable(ref.watch(sessionProvider))) return const EpisodeCalendar();
  return ref.read(inboxRepositoryProvider).episodes();
});

/// The notifications loaded so far (30 per page, the most recent first).
class ActivityFeedState {
  const ActivityFeedState({required this.items, required this.page, required this.lastPage, this.loadingMore = false});

  final List<Activity> items;
  final int page;
  final int lastPage;
  final bool loadingMore;

  bool get hasMore => page < lastPage;
}

final activityFeedProvider = AsyncNotifierProvider.autoDispose<ActivityFeed, ActivityFeedState>(ActivityFeed.new);

class ActivityFeed extends AsyncNotifier<ActivityFeedState> {
  @override
  Future<ActivityFeedState> build() async {
    if (!socialAvailable(ref.watch(sessionProvider))) {
      return const ActivityFeedState(items: [], page: 1, lastPage: 1);
    }
    final first = await ref.read(inboxRepositoryProvider).activity();
    return ActivityFeedState(items: first.items, page: first.currentPage, lastPage: first.lastPage);
  }

  /// The next page, under the others.
  Future<void> loadMore() async {
    final current = state.value;
    if (current == null || !current.hasMore || current.loadingMore) return;
    state = AsyncData(
      ActivityFeedState(items: current.items, page: current.page, lastPage: current.lastPage, loadingMore: true),
    );
    try {
      final next = await ref.read(inboxRepositoryProvider).activity(page: current.page + 1);
      if (!ref.mounted) return;
      final known = {for (final item in current.items) item.id};
      state = AsyncData(
        ActivityFeedState(
          items: [...current.items, ...next.items.where((item) => !known.contains(item.id))],
          page: next.currentPage,
          lastPage: next.lastPage,
        ),
      );
    } catch (_) {
      if (ref.mounted) state = AsyncData(current);
    }
  }
}

const _weekdays = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];
const _months = [
  'janvier', 'février', 'mars', 'avril', 'mai', 'juin', //
  'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre',
];

/// "aujourd’hui", "demain", "hier", or "lundi 24 novembre" (with the year when it isn't this one).
String dayLabel(DateTime at, DateTime now) {
  final day = DateTime(at.year, at.month, at.day);
  final today = DateTime(now.year, now.month, now.day);
  final days = day.difference(today).inHours / 24;
  switch (days.round()) {
    case 0:
      return 'aujourd’hui';
    case 1:
      return 'demain';
    case -1:
      return 'hier';
  }
  final date = '${_weekdays[at.weekday - 1]} ${at.day == 1 ? '1er' : at.day} ${_months[at.month - 1]}';
  return at.year == now.year ? date : '$date ${at.year}';
}

/// « 21:04 ».
String hourMinute(DateTime at) => '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';

/// When an episode comes out: "Demain à 21:00", "Lundi 24 novembre à 08:00"; out already:
/// "Sorti aujourd’hui", "Sorti hier", "Sorti lundi 17 novembre".
String episodeWhen(DateTime at, DateTime now) {
  final day = dayLabel(at, now);
  if (!at.isAfter(now)) return 'Sorti $day';
  return '${day[0].toUpperCase()}${day.substring(1)} à ${hourMinute(at)}';
}

/// How long ago, as on a social network: "à l’instant", "il y a 5 min", "il y a 3 h", "hier",
/// "il y a 4 jours", then the date ("12 novembre").
String timeAgo(DateTime at, DateTime now) {
  final elapsed = now.difference(at);
  if (elapsed.inMinutes < 1) return 'à l’instant';
  if (elapsed.inHours < 1) return 'il y a ${elapsed.inMinutes} min';
  if (elapsed.inHours < 24) return 'il y a ${elapsed.inHours} h';
  final day = dayLabel(at, now);
  if (day == 'hier') return day;
  if (elapsed.inDays < 7) return 'il y a ${elapsed.inDays} jours';
  final date = '${at.day == 1 ? '1er' : at.day} ${_months[at.month - 1]}';
  return at.year == now.year ? date : '$date ${at.year}';
}
