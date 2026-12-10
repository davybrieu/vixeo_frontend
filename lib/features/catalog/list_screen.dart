import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_header.dart';
import '../cinemas/cinemas.dart' show nearbyCinemasList, nearbyMoviesPageProvider;
import '../search/filter_bar.dart';
import '../search/search_filters.dart';
import '../search/search_screen.dart';
import 'catalog_repository.dart';
import 'models.dart';
import 'widgets.dart';

/// "Voir tout" of a home row: every title of the list (trending movies, popular TV shows…) in a
/// grid that loads the next page when its end comes into view; « Filtrer » and « Trier » at the
/// top right (developer's request, 09/12/2026; not for the titles friends watched).
class TitleListScreen extends StatelessWidget {
  const TitleListScreen({super.key, required this.type, required this.list, this.title});

  final MediaType type;

  /// The list of the API: `trending`, `popular`, `top_rated`…
  final String list;

  /// The row's title; without it (address typed by hand), "Films" or "Séries".
  final String? title;

  static String location(MediaType type, String list, String title) =>
      '/browse/${type.name}/$list?title=${Uri.encodeQueryComponent(title)}';

  @override
  Widget build(BuildContext context) {
    final heading = (title == null || title!.trim().isEmpty) ? (type == MediaType.movie ? 'Films' : 'Séries') : title!;
    return _FilteredTitlesPage(
      heading: heading,
      type: type,
      ownOrder: 'Ordre de la liste',
      // Filtered and sorted too: the titles friends watched by the API, the films at the cinema
      // nearby by the app (developer's request, 10/12/2026).
      page: (page, filters) => list == nearbyCinemasList
          ? nearbyMoviesPageProvider((page, filters))
          : titleListProvider((type, list, page, filters)),
    );
  }
}

/// "Voir tout" of « Vous pourriez aussi aimer » on a title page: every recommendation, page by
/// page, filtered and sorted at the top right.
class RecommendationsScreen extends StatelessWidget {
  const RecommendationsScreen({super.key, required this.type, required this.id});

  final MediaType type;
  final int id;

  static String location(MediaType type, int id) => '/title/${type.name}/$id/recommendations';

  @override
  Widget build(BuildContext context) => _FilteredTitlesPage(
    heading: 'Vous pourriez aussi aimer',
    type: type,
    ownOrder: 'Recommandés d’abord',
    page: (page, filters) => recommendationsProvider((type, id, page, filters)),
  );
}

/// "Voir tout" of the movies or TV shows row on a person page, filtered and sorted at the top
/// right (developer's request, 09/12/2026).
class PersonTitlesScreen extends StatelessWidget {
  const PersonTitlesScreen({super.key, required this.id, required this.sort});

  final int id;
  final PersonCreditsType sort;

  static String location(int id, PersonCreditsType sort) =>
      '/person/$id/${sort == PersonCreditsType.movie ? 'movies' : 'shows'}';

  @override
  Widget build(BuildContext context) => _FilteredTitlesPage(
    heading: sort == PersonCreditsType.movie ? 'Films' : 'Séries',
    type: sort == PersonCreditsType.movie ? MediaType.movie : MediaType.tv,
    ownOrder: 'Les plus connus',
    page: (page, filters) => personCreditsProvider((id, sort, page, filters)),
    empty: const EmptyState(icon: Icons.movie_filter_outlined, title: 'Aucun titre disponible pour ce profil'),
  );
}

/// A « Voir tout » page of titles with « Filtrer » (genre, years, rating, voters) and « Trier »
/// at the top right, asked to the API: a page may be short, the grid reads the next ones.
class _FilteredTitlesPage extends StatefulWidget {
  const _FilteredTitlesPage({
    required this.heading,
    required this.type,
    required this.ownOrder,
    required this.page,
    this.filterable = true,
    this.empty,
  });

  final String heading;
  final MediaType type;
  final String ownOrder;
  final FutureProvider<Paged<MediaItem>> Function(int page, SearchFilters filters) page;
  final bool filterable;
  final Widget? empty;

  @override
  State<_FilteredTitlesPage> createState() => _FilteredTitlesPageState();
}

class _FilteredTitlesPageState extends State<_FilteredTitlesPage> {
  /// The genres of the type ([SearchFilters.kind]: movie or TV show).
  late SearchFilters _filters = SearchFilters(
    kind: widget.type == MediaType.movie ? SearchKind.movie : SearchKind.tv,
  );

  @override
  Widget build(BuildContext context) {
    final filters = _filters;
    return _SeeAllPage(
      heading: widget.heading,
      actions: [
        if (widget.filterable) ...[
          SearchFilterButton(filters: filters, onChanged: (f) => setState(() => _filters = f), withRating: true),
          SearchSortButton(
            filters: filters,
            withText: false,
            onChanged: (f) => setState(() => _filters = f),
            withRating: true,
            ownOrder: widget.ownOrder,
          ),
        ],
      ],
      content: _PagedTitles(
        // New filters: their own pages.
        key: ValueKey(filters),
        page: (page) => widget.page(page, filters),
        empty: filters.hasTitleFilters
            ? const EmptyState(
                icon: Icons.filter_alt_off_outlined,
                title: 'Aucun résultat',
                message: 'Aucun titre ne correspond à ces filtres. Modifiez-les avec le bouton en haut à droite.',
              )
            : widget.empty,
      ),
    );
  }
}

/// « Voir tout » of « Distribution » (the whole cast) or « Équipe technique » (everyone else, their
/// jobs) on a title page, 20 at a time (the next ones as the grid scrolls).
class CreditsScreen extends ConsumerWidget {
  const CreditsScreen({super.key, required this.type, required this.id, this.crew = false});

  final MediaType type;
  final int id;

  /// « Équipe technique » (`/title/:type/:id/crew`), else « Distribution »
  /// (`/title/:type/:id/cast`).
  final bool crew;

  static String location(MediaType type, int id, {bool crew = false}) =>
      '/title/${type.name}/$id/${crew ? 'crew' : 'cast'}';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);

    return _SeeAllPage(
      heading: crew ? 'Équipe technique' : 'Distribution',
      content: PagedGrid<Person>(
        page: (page) => crew ? titleCrewProvider((type, id, page)) : titleCreditsProvider((type, id, page)),
        // An actor in two roles: twice, once for each.
        idOf: (person) => '${person.id}:${person.role}',
        // The same cards as the title page's row, as many per line as fit.
        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: PersonCard.widthOf(layout, expanded: true) + layout.cardGap,
          mainAxisExtent: PersonCard.heightOf(layout, expanded: true) + layout.cardGap,
        ),
        itemBuilder: (_, person) => Align(
          alignment: Alignment.topCenter,
          child: PersonCard(person: person, role: person.role, expanded: true),
        ),
        empty: const EmptyState(icon: Icons.people_outline_rounded, title: 'Aucune personne à afficher'),
      ),
    );
  }
}

/// A « Voir tout » page: the header of every page (back arrow, the row's title), then [content]
/// (a sliver), the end of the page clear of what covers it.
class _SeeAllPage extends StatelessWidget {
  const _SeeAllPage({required this.heading, required this.content, this.actions = const []});

  final String heading;
  final Widget content;

  /// At the top right (« Filtrer », « Trier »).
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // TV: the arrow has the focus on arrival.
            VxPageHeader(title: heading, back: true, backAutofocus: layout.isLarge, actions: actions),
            Expanded(
              child: CustomScrollView(
                slivers: [
                  // Room for the focus zoom on TV, like the content of the other pages.
                  SliverToBoxAdapter(child: SizedBox(height: layout.size(0, tv: 16))),
                  content,
                  SliverToBoxAdapter(child: SizedBox(height: pageBottomPadding(context))),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Title cards loaded page by page ([PagedGrid]).
class _PagedTitles extends ConsumerWidget {
  const _PagedTitles({super.key, required this.page, this.empty});

  final FutureProvider<Paged<MediaItem>> Function(int page) page;

  /// Default: « Rien à afficher pour l’instant ».
  final Widget? empty;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    return PagedGrid<MediaItem>(
      page: page,
      idOf: (item) => (item.type, item.id),
      gridDelegate: posterGridDelegate(layout, captionHeight: PosterCard.captionHeightOf(context)),
      itemBuilder: (_, item) => LayoutBuilder(
        builder: (_, c) => PosterCard(item: item, width: c.maxWidth),
      ),
      empty: empty ?? const EmptyState(icon: Icons.movie_filter_outlined, title: 'Rien à afficher pour l’instant'),
    );
  }
}
