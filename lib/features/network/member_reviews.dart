// A member's reviews (« Commentaires et avis », developer's request, 09/12/2026): its comments on
// movies and shows with a rating, which replace the former reviews on its profile page.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/theme.dart';
import '../../core/widgets/add_slot.dart';
import '../../core/widgets/choice.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/focusable.dart';
import '../../core/widgets/filter_menu.dart';
import '../../core/widgets/page_header.dart' show VxHeaderAction;
import '../auth/session.dart';
import '../library/add_titles_screen.dart' show AddTitlesKind, addTitlesLocation;
import '../catalog/catalog_repository.dart' show TitleRef, titlesByIdProvider, titlesKey;
import '../catalog/models.dart';
import '../catalog/widgets.dart' show titlePath;
import '../notifications/inbox.dart' show timeAgo;
import '../search/filter_bar.dart' show pickRatingRange, pickYearRange;
import '../search/search_filters.dart' show RangeStops, ratingRangeLabel, yearRangeLabel;
import '../social/profile_view.dart' show ProfileAddSection, ProfileColumn, ProfileSectionLoading, ProfileSectionMessage;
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
    final spoilers = review.spoilers && !review.isMine;
    final text = (review.isTranslated ? review.translation! : review.body).trim();
    final when = review.createdAt == null ? null : timeAgo(review.createdAt!, DateTime.now());
    final rating = review.rating;
    return VxFocusable(
      borderRadius: layout.size(VxRadius.button, tv: VxRadius.buttonTv),
      semanticLabel: [
        name,
        if (rating != null) '${formatReviewScore(rating)} sur 5',
        if (text.isNotEmpty) spoilers ? 'Contient des spoilers' : text,
        _count(review.repliesCount, 'commentaire'),
        _count(review.likesCount, 'J’aime', plural: 'J’aime'),
        _count(review.viewsCount, 'vue'),
      ].join(', '),
      onPressed: () => context.push('/comments/${review.id}'),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: layout.space(VxSpace.xs)),
        // The poster as high as the text beside it (developer's request, 16/12/2026), in 2:3: every
        // line there is one line, so its height never depends on the width.
        child: IntrinsicHeight(
          child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GestureDetector(
              onTap: () => context.push(titlePath(review.title.type, review.title.id)),
              child: AspectRatio(
                aspectRatio: 2 / 3,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(layout.size(6, tv: 10)),
                  child: NetImage(url: title?.posterUrl, seed: review.title.id),
                ),
              ),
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
                  // A rating without text: « Aucun commentaire » (developer's request, 17/12/2026).
                  if (text.isEmpty) ...[
                    SizedBox(height: layout.space(VxSpace.xxs)),
                    Text(
                      'Aucun commentaire',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: VxText.body(layout.bodySize, color: VxColors.textMuted, height: 1.35),
                    ),
                  ],
                  if (text.isNotEmpty) ...[
                    SizedBox(height: layout.space(VxSpace.xxs)),
                    // Spoilers: blurred; the row opens the comment, where a tap shows it.
                    SpoilerBlur(
                      covered: spoilers,
                      revealable: false,
                      // One line, « … » after it: the rest on the comment's page (developer's
                      // request, 10/12/2026).
                      child: Text(
                        text,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: VxText.body(layout.bodySize, color: VxColors.textSoft, height: 1.35),
                      ),
                    ),
                  ],
                  // Its comments, J'aime and views (developer's request, 09/12/2026).
                  SizedBox(height: layout.space(VxSpace.xs)),
                  _ReviewCounts(review: review),
                ],
              ),
            ),
          ],
        ),
        ),
      ),
    );
  }
}

String _count(int n, String one, {String? plural}) => '$n ${n > 1 ? (plural ?? '${one}s') : one}';

/// A review's comments, J'aime and views, each with its icon.
class _ReviewCounts extends StatelessWidget {
  const _ReviewCounts({required this.review});

  final TitleComment review;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final style = VxText.body(layout.captionSize, color: VxColors.textSecondary);
    final size = layout.size(16, tv: 24);
    Widget item(IconData icon, int n) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: size, color: VxColors.textSecondary),
        SizedBox(width: layout.space(VxSpace.xxs)),
        Text('$n', style: style),
      ],
    );
    return ExcludeSemantics(
      child: Wrap(
        spacing: layout.space(VxSpace.m),
        children: [
          item(Icons.chat_bubble_outline_rounded, review.repliesCount),
          item(review.liked ? Icons.favorite_rounded : Icons.favorite_border_rounded, review.likesCount),
          item(Icons.bar_chart_rounded, review.viewsCount),
        ],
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
    this.onAdd,
  });

  final String title;
  final String username;
  final String emptyMessage;
  final VoidCallback? onSeeAll;

  /// Mine: without a review, the dashed « + » that opens the titles to review (developer's request,
  /// 11/12/2026); a member's: no section at all.
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    final page = ref.watch(memberReviewsProvider((username, 1, const ReviewFilters())));
    final data = page.value;
    if (data == null) {
      return page.hasError
          ? ProfileSectionMessage(title: title, message: 'Impossible de charger les avis.')
          : ProfileSectionLoading(title: title, height: layout.size(96, tv: 160));
    }
    if (data.comments.isEmpty) {
      if (onAdd case final add?) {
        return ProfileAddSection(title: title, label: 'Donner mon avis sur un film ou une série', onAdd: add);
      }
      return const SizedBox.shrink();
    }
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

  /// Type, genre, rating and years, and the sort (developer's request, 09/12/2026).
  ReviewFilters _filters = const ReviewFilters();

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

  (String, int, ReviewFilters) _key(int page) => (widget.username, page, _filters);

  void _more() {
    final last = ref.read(memberReviewsProvider(_key(_pages))).value;
    if (last != null && last.hasMore) setState(() => _pages++);
  }

  void _apply(ReviewFilters filters) {
    if (filters == _filters || !mounted) return;
    setState(() {
      _filters = filters;
      _pages = 1;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  static String _typeLabel(MediaType? type) => switch (type) {
    MediaType.movie => 'Films',
    MediaType.tv => 'Séries',
    _ => 'Tout',
  };

  /// « Filtrer », top right: the type, the genre, the rating and the years, each with its choice.
  Future<void> _chooseFilter(List<String> genres) async {
    double? half(double? v) => v == null ? null : v / 2;
    // The menu stays open: each line reads the filters as they are now.
    await showFilterMenu(
      context,
      items: () {
        final f = _filters;
        return [
        FilterMenuItem('Type', _typeLabel(f.type), () async {
          final type = await showVxChoice<MediaType>(
            context,
            title: 'Type',
            options: const [(null, 'Tout'), (MediaType.movie, 'Films'), (MediaType.tv, 'Séries')],
            selected: f.type,
          );
          if (type != null) _apply(_filters.copyWith(type: (type.$1,)));
        }),
        FilterMenuItem('Genre', f.genre ?? 'Tous', () async {
          final genre = await showVxChoice<String>(
            context,
            title: 'Genre',
            options: [(null, 'Tous les genres'), for (final g in genres) (g, g)],
            selected: f.genre,
          );
          if (genre != null) _apply(_filters.copyWith(genre: (genre.$1,)));
        }),
        FilterMenuItem('Note', ratingRangeLabel(half(f.minRating), half(f.maxRating))?.replaceFirst('Note ', '') ?? 'toutes', () async {
          final picked = await pickRatingRange(
            context,
            title: 'Note',
            min: half(f.minRating),
            max: half(f.maxRating),
            stops: RangeStops.reviewRatings,
          );
          // On 5 in the app, on 10 for the API.
          if (picked != null) {
            _apply(_filters.copyWith(rating: (picked.$1 == null ? null : picked.$1! * 2, picked.$2 == null ? null : picked.$2! * 2)));
          }
        }),
        FilterMenuItem('Années', yearRangeLabel(f.yearFrom, f.yearTo) ?? 'toutes', () async {
          final picked = await pickYearRange(context, from: f.yearFrom, to: f.yearTo);
          if (picked != null) _apply(_filters.copyWith(years: picked));
        }),
      ];
      },
      onReset: () => _filters.filtered ? () => _apply(ReviewFilters(sort: _filters.sort)) : null,
    );
  }

  /// « Trier », top right.
  Future<void> _chooseSort() async {
    final sort = await showSortMenu<ReviewSort>(
      context,
      options: [for (final s in ReviewSort.values) (s, s.label)],
      selected: _filters.sort,
    );
    if (sort != null) _apply(_filters.copyWith(sort: sort));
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
    final pages = [for (var p = 1; p <= _pages; p++) ref.watch(memberReviewsProvider(_key(p)))];
    final reviews = [for (final page in pages) ...?page.value?.comments];
    final genres = pages.first.value?.genres ?? const <String>[];
    // One request per page of 20 (the API gives 100 titles at most at once).
    final posters = {
      for (final page in pages) ..._posters(ref, page.value?.comments ?? const []),
    };
    final loading = pages.any((p) => p.isLoading);
    final error = pages.map((p) => p.error).nonNulls.firstOrNull;
    return NetworkPage(
      title: title,
      controller: _scroll,
      actions: [
        // Mine: rate a film or a show, like the « + » of the other pages (developer's request, 19/12/2026).
        if (widget.mine)
          VxHeaderAction(
            icon: Icons.add_rounded,
            label: 'Donner mon avis sur un film ou une série',
            onPressed: () => context.push(addTitlesLocation(AddTitlesKind.review)),
          ),
        FilterAction(active: _filters.filtered, onPressed: () => _chooseFilter(genres)),
        SortAction(current: _filters.sort.label, active: _filters.sort != ReviewSort.recent, onPressed: _chooseSort),
      ],
      onRefresh: () async {
        setState(() => _pages = 1);
        ref.invalidate(memberReviewsProvider);
      },
      children: [
        if (reviews.isEmpty && !loading)
          error != null
              ? ErrorPanel(error: error, onRetry: () => ref.invalidate(memberReviewsProvider))
              : _filters.filtered
              ? const EmptyState(
                  icon: Icons.filter_alt_off_outlined,
                  title: 'Aucun résultat',
                  message: 'Aucun avis ne correspond à ces filtres. Modifiez-les avec le bouton en haut à droite.',
                )
              : widget.mine
              // Mine (developer's request, 11/12/2026): the dashed « + », no sentence.
              ? Align(
                  alignment: Alignment.topLeft,
                  child: VxAddSlot.poster(
                    context,
                    label: 'Donner mon avis sur un film ou une série',
                    onPressed: () => context.push(addTitlesLocation(AddTitlesKind.review)),
                  ),
                )
              : const EmptyState(icon: Icons.star_outline_rounded, title: 'Aucun avis pour l’instant'),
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
