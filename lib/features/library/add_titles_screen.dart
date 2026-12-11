import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/focusable.dart';
import '../../core/widgets/page_header.dart';
import '../catalog/catalog_repository.dart';
import '../catalog/models.dart';
import '../catalog/paging.dart';
import '../catalog/widgets.dart';
import '../network/comment_composer_screen.dart' show openReviewComposer;
import '../network/widgets.dart' show PosterThumb;
import '../ratings/rating_view.dart';
import '../search/filter_bar.dart';
import '../search/search_filters.dart';
import 'actions.dart';
import 'library.dart';

/// What the page adds a title to (developer's request, 11/12/2026: the « + » of an empty section of
/// my profile): « À voir », my likes, my titles watched, or a review of mine.
enum AddTitlesKind {
  watchlist('watchlist', 'Ajouter à « À voir »'),
  liked('liked', 'Ajouter à vos J’aime'),
  watched('watched', 'Ajouter à vos titres vus'),
  review('review', 'Donner mon avis');

  const AddTitlesKind(this.slug, this.title);

  /// In the address (`/profile/add/liked`).
  final String slug;
  final String title;

  static AddTitlesKind? of(String? slug) => values.where((kind) => kind.slug == slug).firstOrNull;
}

/// The page that adds titles ([AddTitlesKind]).
String addTitlesLocation(AddTitlesKind kind) => '/profile/add/${kind.slug}';

/// One page of the titles to choose: a search ([String], 2 letters at least) or, without one, the
/// catalog browsed with the filters and the order (the most popular first by default); movies and
/// TV shows mixed (« Tout »), 20 of each a page.
final addTitlesPageProvider = FutureProvider.autoDispose.family<Paged<MediaItem>, (String, SearchFilters, int)>((
  ref,
  key,
) async {
  final (query, filters, page) = key;
  Future<Paged<MediaItem>> of(MediaType type) =>
      ref.watch(titlesProvider(TitleQuery(type, filters, query: query, page: page)).future);
  if (filters.kind.mediaType case final type?) return of(type);
  final (movies, shows) = await (of(MediaType.movie), of(MediaType.tv)).wait;
  return Paged(
    items: [
      for (var i = 0; i < movies.items.length || i < shows.items.length; i++) ...[
        if (i < movies.items.length) movies.items[i],
        if (i < shows.items.length) shows.items[i],
      ],
    ],
    page: page,
    totalPages: math.max(movies.totalPages, shows.totalPages),
    totalResults: movies.totalResults == null || shows.totalResults == null
        ? null
        : movies.totalResults! + shows.totalResults!,
  );
});

/// The titles to add (like another app's « Titres favoris »): a search field, « Filtrer » and
/// « Trier » at the top right, then one row a title (poster, name, date, rating) with its button on
/// the right: the heart, « Vu », the bookmark of « À voir » or the star of a review. A press on the
/// row opens the title.
class AddTitlesScreen extends ConsumerStatefulWidget {
  const AddTitlesScreen({super.key, required this.kind});

  final AddTitlesKind kind;

  @override
  ConsumerState<AddTitlesScreen> createState() => _AddTitlesScreenState();
}

class _AddTitlesScreenState extends ConsumerState<AddTitlesScreen> {
  final _search = TextEditingController();
  Timer? _typing;
  String _query = '';
  SearchFilters _filters = const SearchFilters();

  @override
  void dispose() {
    _typing?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 350), () {
      final query = text.trim();
      if (mounted) setState(() => _query = query.length >= 2 ? query : '');
    });
  }

  void _clear() {
    _typing?.cancel();
    _search.clear();
    setState(() => _query = '');
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final query = _query;
    final filters = _filters;
    FutureProvider<Paged<MediaItem>> page(int p) => addTitlesPageProvider((query, filters, p));

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          VxPageHeader(
            title: widget.kind.title,
            back: true,
            search: VxSearchField(
              controller: _search,
              fontSize: layout.size(16, tv: 24),
              hintText: 'Rechercher un film, une série…',
              onChanged: _onChanged,
              onClear: _clear,
            ),
            actions: [
              SearchFilterButton(
                filters: _filters,
                onChanged: (value) => setState(() => _filters = value),
                kinds: const [SearchKind.all, SearchKind.movie, SearchKind.tv],
                withRating: true,
              ),
              SearchSortButton(
                filters: _filters,
                withText: query.isNotEmpty,
                onChanged: (value) => setState(() => _filters = value),
                withRating: true,
              ),
            ],
          ),
          Expanded(
            child: PagedBuilder<MediaItem>(
              key: ValueKey((query, filters)),
              page: page,
              builder: (context, pages, nearEnd) {
                if (pages.error case final error?) {
                  return ErrorPanel(error: error, onRetry: () => ref.invalidate(page(1)));
                }
                if (pages.loaded == 0) return const Center(child: CircularProgressIndicator());
                // A title once (a search may give it on two pages).
                final seen = <TitleRef>{};
                final items = [
                  for (final item in pages.items)
                    if (seen.add((type: item.type, id: item.id))) item,
                ];
                if (items.isEmpty) {
                  return const EmptyState(
                    icon: Icons.search_off_rounded,
                    title: 'Aucun résultat',
                    message: 'Aucun titre ne correspond à cette recherche ou à ces filtres.',
                  );
                }
                return ListView.separated(
                  padding: pageContentPadding(context),
                  itemCount: items.length + 1,
                  separatorBuilder: (_, i) => i < items.length - 1
                      ? const Divider(height: 1, thickness: 1, color: VxColors.line)
                      : const SizedBox.shrink(),
                  itemBuilder: (context, i) {
                    if (i == items.length) return PagedFooter(pages: pages, page: page);
                    nearEnd(i, items.length);
                    return _AddTitleRow(item: items[i], kind: widget.kind, autofocus: i == 0 && DeviceInfo.isTv);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _AddTitleRow extends ConsumerWidget {
  const _AddTitleRow({required this.item, required this.kind, this.autofocus = false});

  final MediaItem item;
  final AddTitlesKind kind;
  final bool autofocus;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    final saved = ref.watch(libraryProvider.select((state) => state.value?.forItem(item)));
    final (icon, activeIcon, label, active) = switch (kind) {
      AddTitlesKind.liked => (
        Icons.favorite_border_rounded,
        Icons.favorite_rounded,
        saved?.isLiked ?? false ? 'Je n’aime plus' : 'J’aime',
        saved?.isLiked ?? false,
      ),
      AddTitlesKind.watched => (
        Icons.visibility_outlined,
        Icons.check_circle_rounded,
        saved?.isWatched ?? false ? 'Marquer comme non vu' : 'Marquer comme vu',
        saved?.isWatched ?? false,
      ),
      AddTitlesKind.watchlist => (
        Icons.bookmark_border_rounded,
        Icons.bookmark_rounded,
        saved?.isFavorite ?? false ? 'Retirer de « À voir »' : 'Ajouter à « À voir »',
        saved?.isFavorite ?? false,
      ),
      AddTitlesKind.review => (Icons.star_outline_rounded, Icons.star_rounded, 'Donner mon avis', false),
    };
    final kindLabel = item.type == MediaType.movie ? 'Film' : 'Série';
    final detail = [kindLabel, ?item.released].join(' · ');
    final rating = item.shownRating;

    return Padding(
      padding: EdgeInsets.symmetric(vertical: layout.space(VxSpace.xs)),
      child: Row(
        children: [
          Expanded(
            child: VxFocusable(
              autofocus: autofocus,
              borderRadius: layout.size(VxRadius.button, tv: VxRadius.buttonTv),
              semanticLabel: '${item.title}, $detail',
              onPressed: () => context.push(titlePath(item.type, item.id)),
              child: Row(
                children: [
                  PosterThumb(url: item.posterUrl, width: layout.size(56, tv: 88), seed: item.id),
                  SizedBox(width: layout.space(VxSpace.m)),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: VxText.body(layout.bodySize, weight: FontWeight.w700),
                        ),
                        SizedBox(height: layout.space(VxSpace.xxs)),
                        Text(detail, style: VxText.body(layout.captionSize, color: VxColors.textSecondary)),
                        if (rating != null) ...[
                          SizedBox(height: layout.space(VxSpace.xxs)),
                          RatingLabel(
                            site: rating.$1,
                            value: rating.$2.value,
                            fontSize: layout.captionSize,
                            color: VxColors.textSecondary,
                            logoMaxWidth: layout.size(26, tv: 40),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(width: layout.space(VxSpace.s)),
          VxIconAction(
            icon: active ? activeIcon : icon,
            label: label,
            active: active,
            dense: true,
            onPressed: () => switch (kind) {
              AddTitlesKind.liked => toggleLiked(context, item),
              AddTitlesKind.watched => toggleWatched(context, item),
              AddTitlesKind.watchlist => toggleFavorite(context, item),
              AddTitlesKind.review => openReviewComposer(context, (type: item.type, id: item.id)),
            },
          ),
        ],
      ),
    );
  }
}
