// A member's reviews (« Commentaires et avis », developer's request, 09/12/2026): its comments on
// movies and shows with a rating, which replace the former reviews on its profile page.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/focusable.dart';
import '../auth/session.dart';
import '../catalog/catalog_repository.dart' show TitleRef, titlesByIdProvider, titlesKey;
import '../catalog/models.dart';
import '../catalog/widgets.dart' show titlePath;
import '../notifications/inbox.dart' show timeAgo;
import '../social/profile_view.dart' show ProfileColumn, ProfileSectionLoading, ProfileSectionMessage;
import '../tmdb/rating_form.dart' show StarRow;
import '../tmdb/tmdb.dart' show formatReviewScore;
import 'title_comments.dart';
import 'widgets.dart';

/// The posters of the titles of [reviews], asked in one request.
Map<TitleRef, MediaItem> _posters(WidgetRef ref, List<TitleComment> reviews) {
  final refs = {for (final r in reviews) r.title}.toList();
  if (refs.isEmpty) return const {};
  return ref.watch(titlesByIdProvider(titlesKey(refs))).value ?? const {};
}

/// A review: the title's poster, its name, the stars, the beginning of the text and its date; a
/// press opens the comment and its replies.
class ReviewCommentRow extends StatelessWidget {
  const ReviewCommentRow({super.key, required this.review, this.title});

  final TitleComment review;

  /// The title (its poster), when known.
  final MediaItem? title;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final name = title?.title ?? review.titleName ?? '';
    final text = review.spoilers && !review.isMine
        ? 'Contient des spoilers'
        : (review.isTranslated ? review.translation! : review.body).trim();
    final when = review.createdAt == null ? null : timeAgo(review.createdAt!, DateTime.now());
    final rating = review.rating;
    return VxFocusable(
      borderRadius: layout.size(VxRadius.button, tv: VxRadius.buttonTv),
      semanticLabel: [
        name,
        if (rating != null) '${formatReviewScore(rating)} sur 5',
        if (text.isNotEmpty) text,
      ].join(', '),
      onPressed: () => context.push('/comments/${review.id}'),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: layout.space(VxSpace.xs)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GestureDetector(
              onTap: () => context.push(titlePath(review.title.type, review.title.id)),
              child: PosterThumb(url: title?.posterUrl, width: layout.size(52, tv: 80), seed: review.title.id),
            ),
            SizedBox(width: layout.space(VxSpace.s)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: VxText.body(layout.bodySize, weight: FontWeight.w600),
                  ),
                  SizedBox(height: layout.space(VxSpace.xxs)),
                  Row(
                    children: [
                      if (rating != null) StarRow(value: rating, size: layout.size(15, tv: 22)),
                      if (when != null) ...[
                        SizedBox(width: layout.space(VxSpace.xs)),
                        Flexible(
                          child: Text(
                            when,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: VxText.body(layout.captionSize, color: VxColors.textMuted),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (text.isNotEmpty) ...[
                    SizedBox(height: layout.space(VxSpace.xxs)),
                    Text(
                      text,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: VxText.body(layout.bodySize, color: VxColors.textSoft, height: 1.35),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// « Mes avis » / « Ses avis » on a profile page (the « Profil » tab): the 3 latest, and « Voir
/// tout » with their number.
class ProfileTitleReviewsSection extends ConsumerWidget {
  const ProfileTitleReviewsSection({
    super.key,
    required this.title,
    required this.username,
    required this.emptyMessage,
    this.onSeeAll,
  });

  final String title;
  final String username;
  final String emptyMessage;
  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    final page = ref.watch(memberReviewsProvider((username, 1)));
    final data = page.value;
    if (data == null) {
      return page.hasError
          ? ProfileSectionMessage(title: title, message: 'Impossible de charger les avis.')
          : ProfileSectionLoading(title: title, height: layout.size(96, tv: 160));
    }
    if (data.comments.isEmpty) return ProfileSectionMessage(title: title, message: emptyMessage);
    final latest = data.comments.take(3).toList();
    final posters = _posters(ref, latest);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(title, onSeeAll: onSeeAll, count: data.total),
        ProfileColumn(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, review) in latest.indexed) ...[
                if (i > 0) const Divider(height: 1, thickness: 1, color: VxColors.line),
                ReviewCommentRow(review: review, title: posters[review.title]),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Every review of a member (« Mes avis » `/reviews`, « Ses avis » `/member/:username/reviews`),
/// 20 at a time as the page scrolls.
class MemberReviewsScreen extends ConsumerStatefulWidget {
  const MemberReviewsScreen({super.key, required this.username, this.mine = false});

  /// Empty: no username yet (mine), nothing to show.
  final String username;
  final bool mine;

  @override
  ConsumerState<MemberReviewsScreen> createState() => _MemberReviewsScreenState();
}

class _MemberReviewsScreenState extends ConsumerState<MemberReviewsScreen> {
  final _scroll = ScrollController();

  /// Pages read so far (the next one when the end comes near).
  int _pages = 1;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 600) _more();
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _more() {
    final last = ref.read(memberReviewsProvider((widget.username, _pages))).value;
    if (last != null && last.hasMore) setState(() => _pages++);
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.mine ? 'Mes avis' : 'Ses avis';
    if (widget.username.isEmpty) {
      return NetworkPage(
        title: title,
        children: const [
          EmptyState(
            icon: Icons.star_outline_rounded,
            title: 'Aucun avis',
            message: 'Choisissez un pseudo pour publier vos avis.',
          ),
        ],
      );
    }
    final pages = [for (var p = 1; p <= _pages; p++) ref.watch(memberReviewsProvider((widget.username, p)))];
    final reviews = [for (final page in pages) ...?page.value?.comments];
    // One request per page of 20 (the API gives 100 titles at most at once).
    final posters = {
      for (final page in pages) ..._posters(ref, page.value?.comments ?? const []),
    };
    final loading = pages.any((p) => p.isLoading);
    final error = pages.map((p) => p.error).nonNulls.firstOrNull;
    return NetworkPage(
      title: title,
      controller: _scroll,
      onRefresh: () async {
        setState(() => _pages = 1);
        ref.invalidate(memberReviewsProvider);
      },
      children: [
        if (reviews.isEmpty && !loading)
          error != null
              ? ErrorPanel(error: error, onRetry: () => ref.invalidate(memberReviewsProvider))
              : EmptyState(
                  icon: Icons.star_outline_rounded,
                  title: 'Aucun avis',
                  message: widget.mine
                      ? 'Donnez votre avis sur un film ou une série depuis sa fiche : il apparaîtra ici.'
                      : 'Ses avis sur les films et les séries apparaîtront ici.',
                ),
        for (final (i, review) in reviews.indexed) ...[
          if (i > 0) const Divider(height: 1, thickness: 1, color: VxColors.line),
          ReviewCommentRow(review: review, title: posters[review.title]),
        ],
        if (loading) const NetworkLoading(),
      ],
    );
  }
}

/// « Mes avis » (`/reviews`): my reviews, as a member sees them.
class MyReviewsScreen extends ConsumerWidget {
  const MyReviewsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => MemberReviewsScreen(
    username: ref.watch(sessionProvider.select((s) => s.profile?.username?.trim() ?? '')),
    mine: true,
  );
}
