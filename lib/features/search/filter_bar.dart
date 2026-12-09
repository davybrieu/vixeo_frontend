import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/device/layout.dart';
import '../../core/widgets/chips.dart';
import '../../core/widgets/choice.dart';
import '../../core/widgets/filter_menu.dart';
import '../../core/widgets/range_slider.dart';
import '../catalog/catalog_repository.dart';
import '../catalog/models.dart';
import 'search_filters.dart';

export '../../core/widgets/chips.dart';

/// [filters] with another type: a genre the type doesn't have (e.g. "Horreur" for TV shows) is
/// dropped. The type chips and the « Voir tout »
/// buttons of the search's "Tout" both go through it.
SearchFilters filtersOfKind(SearchFilters filters, SearchKind kind, Map<MediaType, List<Genre>>? genres) {
  final keepGenre = filters.genre == null || genres == null || genresFor(kind, genres).contains(filters.genre);
  return filters.copyWith(kind: kind, genre: keepGenre ? null : () => null);
}

/// Genres offered for a type filter: movie or TV genres, or both for "Tout" (TMDb ids differ
/// between the two lists for some genres, e.g. "Action" and "Action & Adventure").
List<Genre> genresFor(SearchKind kind, Map<MediaType, List<Genre>> all) {
  final type = kind.mediaType;
  if (type != null) return all[type] ?? const [];
  final union = <Genre>{...?all[MediaType.movie], ...?all[MediaType.tv]}.toList();
  return union..sort((a, b) => _fold(a.name).compareTo(_fold(b.name)));
}

String _fold(String s) => s
    .toLowerCase()
    .replaceAll(RegExp('[éèêë]'), 'e')
    .replaceAll(RegExp('[àâä]'), 'a')
    .replaceAll(RegExp('[îï]'), 'i')
    .replaceAll(RegExp('[ôö]'), 'o')
    .replaceAll(RegExp('[ùûü]'), 'u')
    .replaceAll('ç', 'c');

/// The types of the search page, in a row of chips (Tout, Films, Séries, Personnes, Comptes): the
/// filters and the order are at the top right of the page ([SearchFilterButton],
/// [SearchSortButton]; developer's request, 09/12/2026).
class SearchKindChips extends ConsumerWidget {
  const SearchKindChips({super.key, required this.filters, required this.onChanged, this.kinds = SearchKind.values});

  final SearchFilters filters;
  final ValueChanged<SearchFilters> onChanged;
  final List<SearchKind> kinds;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    final gap = FilterBar.gapOf(layout);
    final genres = ref.watch(allGenresProvider).value;
    return FilterBar(
      child: Row(
        children: [
          for (final (i, kind) in kinds.indexed) ...[
            if (i > 0) SizedBox(width: gap),
            FilterChipButton(
              label: kind.label,
              selected: filters.kind == kind,
              onPressed: () => onChanged(filtersOfKind(filters, kind, genres)),
            ),
          ],
        ],
      ),
    );
  }
}

/// « Filtrer » of titles (developer's request, 09/12/2026): [kinds] (when more than one, the
/// type is a line of the menu: « À voir », J'aime, titles watched), the genre, the years and, with
/// [withRating], « Note » and « Votants » (the rating each card shows: IMDb's, else TMDb's). Not
/// for people nor accounts.
class SearchFilterButton extends ConsumerWidget {
  const SearchFilterButton({
    super.key,
    required this.filters,
    required this.onChanged,
    this.kinds = const [],
    this.withRating = false,
  });

  final SearchFilters filters;
  final ValueChanged<SearchFilters> onChanged;

  /// Types offered in the menu (none: the page has its own chips).
  final List<SearchKind> kinds;
  final bool withRating;

  /// The filters cleared, the type and the order kept.
  static SearchFilters cleared(SearchFilters f, {bool kind = false}) => SearchFilters(
    kind: kind ? SearchKind.all : f.kind,
    sort: f.sort,
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final genres = ref.watch(allGenresProvider).value;
    final typeInMenu = kinds.length > 1;
    final active = filters.hasTitleFilters || (typeInMenu && filters.kind != SearchKind.all);

    Future<void> open() async {
      final f = filters;
      await showFilterMenu(
        context,
        items: [
          if (typeInMenu)
            FilterMenuItem('Type', f.kind.label, () async {
              final choice = await showVxChoice<SearchKind>(
                context,
                title: 'Type',
                selected: f.kind,
                options: [for (final k in kinds) (k, k.label)],
              );
              final kind = choice?.$1;
              if (kind != null) onChanged(filtersOfKind(f, kind, genres));
            }),
          FilterMenuItem('Genre', f.genre?.name ?? 'Tous', () async {
            if (genres == null) return;
            final choice = await showVxChoice<Genre>(
              context,
              title: 'Genre',
              selected: f.genre,
              options: [(null, 'Tous les genres'), for (final g in genresFor(f.kind, genres)) (g, g.name)],
            );
            if (choice != null) onChanged(f.copyWith(genre: () => choice.$1));
          }),
          FilterMenuItem('Années', yearRangeLabel(f.yearFrom, f.yearTo) ?? 'toutes', () async {
            final range = await pickYearRange(context, from: f.yearFrom, to: f.yearTo);
            if (range != null) onChanged(f.copyWith(yearFrom: () => range.$1, yearTo: () => range.$2));
          }),
          if (withRating) ...[
            FilterMenuItem('Note', ratingRangeLabel(f.minRating, f.maxRating)?.replaceFirst('Note ', '') ?? 'toutes', () async {
              final range = await pickRatingRange(context, title: 'Note', min: f.minRating, max: f.maxRating);
              if (range != null) onChanged(f.copyWith(minRating: () => range.$1, maxRating: () => range.$2));
            }),
            FilterMenuItem('Votants', votesRangeLabel(f.minVotes, f.maxVotes)?.replaceFirst('Votants ', '') ?? 'tous', () async {
              final range = await pickVotesRange(context, min: f.minVotes, max: f.maxVotes);
              if (range != null) onChanged(f.copyWith(minVotes: () => range.$1, maxVotes: () => range.$2));
            }),
          ],
        ],
        onReset: active ? () => onChanged(cleared(f, kind: typeInMenu)) : null,
      );
    }

    return FilterAction(active: active, onPressed: open);
  }
}

/// « Trier » of titles: the orders offered with or without a text, [withRating], on [saved]
/// titles (« Ajoutés récemment », « Titre (A–Z) ») or not.
class SearchSortButton extends StatelessWidget {
  const SearchSortButton({
    super.key,
    required this.filters,
    required this.withText,
    required this.onChanged,
    this.withRating = false,
    this.saved = false,
    this.ownOrder,
  });

  final SearchFilters filters;
  final bool withText;
  final ValueChanged<SearchFilters> onChanged;
  final bool withRating;
  final bool saved;

  /// The name of a list's own order (« Voir tout », a person's titles: « Les plus connus »…),
  /// offered first; [SearchFilters.sort] null means it.
  final String? ownOrder;

  @override
  Widget build(BuildContext context) {
    if (ownOrder case final own?) {
      final sort = filters.sort;
      return SortAction(
        current: sort?.label ?? own,
        active: sort != null,
        onPressed: () async {
          // « relevance » stands for the list's own order here (never asked to the API).
          final chosen = await showSortMenu<SearchSort>(
            context,
            selected: sort ?? SearchSort.relevance,
            options: [
              (SearchSort.relevance, own),
              for (final s in SearchSort.available(withText: false, withRating: withRating)) (s, s.label),
            ],
          );
          if (chosen != null) onChanged(filters.copyWith(sort: () => chosen == SearchSort.relevance ? null : chosen));
        },
      );
    }
    final order = filters.sortFor(withText: withText);
    final byDefault = filters.copyWith(sort: () => null).sortFor(withText: withText);
    return SortAction(
      current: order.labelFor(saved: saved),
      active: order != byDefault,
      onPressed: () async {
        final sort = await showSortMenu<SearchSort>(
          context,
          selected: order,
          options: [
            for (final s in SearchSort.available(withText: withText, withRating: withRating, saved: saved))
              (s, s.labelFor(saved: saved)),
          ],
        );
        if (sort != null) onChanged(filters.copyWith(sort: () => sort == byDefault ? null : sort));
      },
    );
  }
}

/// « Années » with a two-thumb slider (1900 to this year, developer's request, 21/11/2026): the
/// first and last years chosen (null: no limit), or null when closed without applying.
Future<(int?, int?)?> pickYearRange(BuildContext context, {required int? from, required int? to}) async {
  final stops = RangeStops.years();
  final picked = await showVxRange(
    context,
    title: 'Années',
    count: stops.count,
    selected: stops.indexesOf(from, to),
    valueLabel: (i) => '${stops.values[i]}',
    summary: (start, end) {
      final (from, to) = stops.valuesAt((start, end));
      return yearRangeLabel(from, to) ?? 'Toutes les années';
    },
  );
  return picked == null ? null : stops.valuesAt(picked);
}

/// A rating range with a two-thumb slider ([stops]: 0 to 10 by half points for the search, 0 to 5
/// for « Mes avis »). Null when closed without applying.
Future<(double?, double?)?> pickRatingRange(
  BuildContext context, {
  required String title,
  required double? min,
  required double? max,
  RangeStops<double> stops = RangeStops.ratings,
}) async {
  final picked = await showVxRange(
    context,
    title: title,
    count: stops.count,
    selected: stops.indexesOf(min, max),
    valueLabel: (i) => formatRatingBound(stops.values[i]),
    summary: (start, end) {
      final (min, max) = stops.valuesAt((start, end));
      return ratingRangeLabel(min, max) ?? 'Toutes les notes';
    },
  );
  return picked == null ? null : stops.valuesAt(picked);
}

/// « Votants » with a two-thumb slider (0 to 1 000 000 and more): voters of the rating shown
/// (IMDb's, else TMDb's). Null when closed without applying.
Future<(int?, int?)?> pickVotesRange(BuildContext context, {required int? min, required int? max}) async {
  const stops = RangeStops.votes;
  final picked = await showVxRange(
    context,
    title: 'Votants',
    count: stops.count,
    selected: stops.indexesOf(min, max),
    valueLabel: (i) => '${formatCount(stops.values[i])}${i == stops.count - 1 ? '+' : ''}',
    summary: (start, end) {
      final (min, max) = stops.valuesAt((start, end));
      return votesRangeLabel(min, max) ?? 'Sans limite de votants';
    },
  );
  return picked == null ? null : stops.valuesAt(picked);
}
