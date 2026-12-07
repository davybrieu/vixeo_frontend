import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/links.dart';
import '../../core/theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/focus_navigation.dart' show vxTraversalPolicy;
import '../../core/widgets/focusable.dart';
import '../../core/widgets/page_header.dart';
import '../catalog/catalog_repository.dart';
import '../catalog/hero.dart' show TitleFacts;
import '../catalog/models.dart' show MediaItem, MediaType, Paged, TitleRatings, TitleSummary;
import '../catalog/paging.dart';
import '../ratings/ratings_sheet.dart' show showAllRatings;
import 'cinema_filters_sheet.dart';
import 'cinema_place_screen.dart';
import 'cinemas.dart';
import 'location.dart';

/// « Sorties au cinéma » (tab, `/releases`; developer's request, 30/11/2026): the cinemas near a
/// place, the nearest first, each with its logo, its films and their showtimes of the day
/// (« 20:30 · VOSTFR »). At the top right, « Filtres » (`showCinemaFilters`): the radius, the day,
/// some cinemas, a genre, a minimum rating, and the place (`/releases/place`: the device's exact
/// position by default, or a town or an address). A press on a showtime opens its booking page
/// (not on a TV), on a film its page in Vixeo.
///
/// The showtimes come from the API (its copy of MesSéances, vixeo_backend/docs/cinemas.md),
/// 20 cinemas at a time, the next ones while scrolling. The API applies the radius, the day, the
/// cinemas and the genre before paging; only the minimum rating (IMDb, else TMDb, that the API
/// doesn't keep for cinemas) is applied here.
class CinemasScreen extends ConsumerStatefulWidget {
  const CinemasScreen({super.key});

  static const location = '/releases';

  @override
  ConsumerState<CinemasScreen> createState() => _CinemasScreenState();
}

class _CinemasScreenState extends ConsumerState<CinemasScreen> {
  CinemaFilters _filters = CinemaFilters(radiusKm: 20, date: DateTime.now());

  /// The filter panel. Its cinemas: the 20 nearest ones within the radius that day, and its genres
  /// those the API gives for that day (the first page, in the cache when no filter is set).
  Future<void> _openFilters(BuildContext context, CinemaOrigin origin) async {
    var cinemas = const <NearbyCinema>[];
    var genres = const <String>[];
    try {
      final first = await ref.read(
        nearbyCinemasProvider((
          lat: origin.lat,
          lng: origin.lng,
          date: cinemaDateKey(_filters.date),
          page: 1,
          radiusKm: _filters.radiusKm,
          genre: null,
          cinemas: '',
        )).future,
      );
      cinemas = first.items;
      genres =
          (first is CinemasPage ? first.genres : null) ??
          ({for (final cinema in cinemas) for (final film in cinema.films) ...film.genres}.toList()..sort());
    } catch (_) {
      // The panel opens anyway, without the lists.
    }
    if (!mounted || !context.mounted) return;
    final selected = await showCinemaFilters(context, initial: _filters, cinemas: cinemas, genres: genres);
    if (!mounted || !context.mounted || selected == null) return;
    if (selected.changePlace) {
      _choosePlace(context);
      return;
    }
    setState(() => _filters = selected);
  }

  bool _isToday(DateTime day, DateTime now) => day.year == now.year && day.month == now.month && day.day == now.day;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final origin = ref.watch(cinemaOriginProvider);

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          VxPageHeader(
            title: 'Sorties au cinéma',
            actions: [
              VxHeaderAction(
                icon: Icons.tune_rounded,
                label: 'Filtres',
                active: !_filters.isDefault || !_isToday(_filters.date, now),
                onPressed: origin.value == null ? null : () => _openFilters(context, origin.value!),
              ),
            ],
          ),
          Expanded(
            // The error first: one keeps the place before it (Riverpod), which is not where to look.
            child: switch (origin) {
              AsyncValue(error: final LocationFailure failure) => _NoPosition(problem: failure.problem),
              AsyncValue(:final error?) => ErrorPanel(error: error, onRetry: () => ref.invalidate(cinemaOriginProvider)),
              AsyncValue(value: final found?) => _CinemaList(origin: found, filters: _filters),
              _ => const _Locating(),
            },
          ),
        ],
      ),
    );
  }
}

void _choosePlace(BuildContext context) => context.push(CinemaPlaceScreen.location);

/// While the device looks for its position.
class _Locating extends StatelessWidget {
  const _Locating();

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          SizedBox(height: layout.space(VxSpace.m)),
          Text('Recherche de votre position…', style: VxText.body(layout.bodySize, color: VxColors.textSecondary)),
        ],
      ),
    );
  }
}

/// No position: why, and what to do (choose a place, allow the location, turn it on).
class _NoPosition extends ConsumerWidget {
  const _NoPosition({required this.problem});

  final LocationProblem problem;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    final message = switch (problem) {
      LocationProblem.serviceOff => 'La localisation de l’appareil est désactivée. Activez-la, ou choisissez une ville.',
      LocationProblem.denied => 'Vixeo n’a pas accès à votre position. Autorisez-la, ou choisissez une ville.',
      LocationProblem.deniedForever =>
        'L’accès à votre position est refusé dans les réglages de l’appareil. Autorisez-le, ou choisissez une ville.',
      LocationProblem.unavailable => 'Votre position est introuvable. Choisissez une ville ou une adresse.',
    };
    final second = switch (problem) {
      LocationProblem.serviceOff => ('Activer la localisation', () => _openSettings(ref)),
      LocationProblem.denied => ('Autoriser', () => ref.invalidate(cinemaOriginProvider)),
      LocationProblem.deniedForever => ('Ouvrir les réglages', () => _openSettings(ref)),
      LocationProblem.unavailable => ('Réessayer', () => ref.invalidate(cinemaOriginProvider)),
    };
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: pageContentPadding(context),
      children: [
        EmptyState(
          icon: Icons.location_off_rounded,
          title: 'Où êtes-vous ?',
          message: message,
          action: Wrap(
            alignment: WrapAlignment.center,
            spacing: layout.space(VxSpace.s),
            runSpacing: layout.space(VxSpace.s),
            children: [
              VxButton(
                label: 'Choisir un lieu',
                icon: Icons.search_rounded,
                autofocus: true,
                onPressed: () => _choosePlace(context),
              ),
              VxButton(label: second.$1, kind: VxButtonKind.secondary, onPressed: second.$2),
            ],
          ),
        ),
      ],
    );
  }

  /// The system's settings; back in Vixeo, the position is asked again.
  Future<void> _openSettings(WidgetRef ref) async {
    await ref.read(deviceLocatorProvider).openSettings(problem);
    ref.invalidate(cinemaOriginProvider);
  }
}

/// The cinemas near [origin] on the selected date and within the selected radius, 20 at a time.
class _CinemaList extends ConsumerWidget {
  const _CinemaList({required this.origin, required this.filters});

  final CinemaOrigin origin;
  final CinemaFilters filters;

  /// How many cinemas a key of [titlesByIdProvider] covers: the films of a page are asked once,
  /// those of the pages before keep their answer while the next ones load.
  static const _titlesChunk = 20;

  FutureProvider<Paged<NearbyCinema>> _page(int page) => nearbyCinemasProvider((
    lat: origin.lat,
    lng: origin.lng,
    date: cinemaDateKey(filters.date),
    page: page,
    radiusKm: filters.radiusKm,
    genre: filters.genre,
    cinemas: (filters.cinemaIds.toList()..sort()).join(','),
  ));

  Future<void> _refresh(WidgetRef ref) async {
    try {
      if (origin.device) {
        // The device may have moved: its position again (the list follows).
        ref.invalidate(cinemaOriginProvider);
        await ref.read(cinemaOriginProvider.future);
      }
      ref.invalidate(nearbyCinemasProvider);
      await ref.read(_page(1).future);
    } catch (_) {
      // Shown by the page.
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    final first = ref.watch(_page(1)).value;
    final meta = first is CinemasPage ? first : null;
    final now = DateTime.now();

    return RefreshIndicator(
      onRefresh: () => _refresh(ref),
      child: PagedBuilder<NearbyCinema>(
        // Another place or another day: from the first page again.
        key: ValueKey(
          '${origin.lat},${origin.lng},${cinemaDateKey(filters.date)},${filters.radiusKm},'
          '${filters.genre},${(filters.cinemaIds.toList()..sort()).join(',')}',
        ),
        page: _page,
        builder: (context, pages, nearEnd) {
          if (pages.error != null) {
            return ErrorPanel(error: pages.error!, onRetry: () => ref.invalidate(_page(1)));
          }
          if (pages.loaded == 0) return const Center(child: CircularProgressIndicator());
          if (pages.items.isEmpty) {
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: pageContentPadding(context),
              children: [
                if (meta != null && !meta.available)
                  const EmptyState(
                    icon: Icons.theaters_rounded,
                    title: 'Séances bientôt disponibles',
                    message: 'Les horaires des cinémas ne sont pas encore disponibles. Revenez un peu plus tard.',
                  )
                else if (meta != null && meta.syncing)
                  EmptyState(
                    icon: Icons.hourglass_top_rounded,
                    title: 'Recherche des séances',
                    message:
                        'Vixeo actualise les horaires des cinémas. Revenez dans quelques minutes, '
                        'ou tirez la page vers le bas.',
                    action: VxButton(
                      label: 'Actualiser',
                      icon: Icons.refresh_rounded,
                      kind: VxButtonKind.secondary,
                      onPressed: () => ref.invalidate(nearbyCinemasProvider),
                    ),
                  )
                else
                  EmptyState(
                    icon: Icons.theaters_rounded,
                    title: 'Aucune séance à proximité',
                    message:
                        'Aucun cinéma à moins de ${filters.radiusKm} km ne projette de film '
                        '${cinemaDayName(filters.date, now)}. Modifiez les filtres ou le lieu.',
                    action: VxButton(
                      label: 'Choisir un lieu',
                      icon: Icons.search_rounded,
                      kind: VxButtonKind.secondary,
                      onPressed: () => _choosePlace(context),
                    ),
                  ),
              ],
            );
          }
          // The IMDb (else TMDb) ratings of the films: one request per 20 cinemas.
          final titleItems = <TitleRef, MediaItem>{};
          var titlesLoading = false;
          for (var start = 0; start < pages.items.length; start += _titlesChunk) {
            final refs = [
              for (final cinema in pages.items.skip(start).take(_titlesChunk))
                for (final film in cinema.films)
                  if (film.tmdbId != null) (type: MediaType.movie, id: film.tmdbId!),
            ];
            if (refs.isEmpty) continue;
            final titles = ref.watch(titlesByIdProvider(titlesKey(refs)));
            titleItems.addAll(titles.value ?? const {});
            titlesLoading = titlesLoading || titles.isLoading;
          }
          final minRating = filters.minRating;
          final cinemas = minRating == null
              ? pages.items
              : [
                  for (final cinema in pages.items)
                    if (cinema.withFilms(cinema.films.where((film) => _rated(film, titleItems, minRating)).toList())
                        case final kept?)
                      kept,
                ];
          final count = cinemas.length;
          if (count == 0) {
            // Every cinema read so far filtered out: the next page, or the ratings still to come.
            if (!pages.complete || titlesLoading) {
              if (pages.failedPage != null) return Center(child: PagedFooter(pages: pages, page: _page));
              if (!pages.complete) nearEnd(0, 0);
              return const Center(child: CircularProgressIndicator());
            }
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: pageContentPadding(context),
              children: const [
                EmptyState(
                  icon: Icons.filter_alt_off_rounded,
                  title: 'Aucun résultat',
                  message: 'Aucun film ne correspond à ces filtres. Modifiez-les avec le bouton en haut à droite.',
                ),
              ],
            );
          }
          return ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: pageContentPadding(context),
            itemCount: count + 1,
            itemBuilder: (context, index) {
              if (index == count) {
                return Column(
                  children: [
                    PagedFooter(pages: pages, page: _page),
                    if (pages.complete)
                      Padding(
                        padding: EdgeInsets.only(top: layout.sectionGap),
                        child: Text(
                          _source(meta?.syncedAt),
                          textAlign: TextAlign.center,
                          style: VxText.body(layout.captionSize, color: VxColors.textMuted),
                        ),
                      ),
                  ],
                );
              }
              nearEnd(index, count);
              final cinema = cinemas[index];
              return Padding(
                padding: EdgeInsets.only(bottom: layout.listGap),
                child: CinemaCard(cinema: cinema, titleItems: titleItems),
              );
            },
          );
        },
      ),
    );
  }

  /// The film's rating (IMDb, else TMDb) reaches [minRating]; a film without one is left out.
  static bool _rated(CinemaFilm film, Map<TitleRef, MediaItem> titles, double minRating) {
    final title = film.tmdbId == null ? null : titles[(type: MediaType.movie, id: film.tmdbId!)];
    final shown = title?.shownRating;
    return shown != null && shown.$2.value >= minRating;
  }

  /// « Horaires fournis par les cinémas, via MesSéances · mis à jour à 14:05 ».
  static String _source(DateTime? syncedAt) {
    const source = 'Horaires fournis par les cinémas, via MesSéances';
    if (syncedAt == null) return source;
    final now = DateTime.now();
    final time = '${syncedAt.hour.toString().padLeft(2, '0')}:${syncedAt.minute.toString().padLeft(2, '0')}';
    final sameDay = syncedAt.year == now.year && syncedAt.month == now.month && syncedAt.day == now.day;
    return sameDay ? '$source · mis à jour à $time' : '$source · mis à jour le ${syncedAt.day}/${syncedAt.month} à $time';
  }
}

/// A cinema: its logo (the initials without one), its name and address; then its films, their
/// rating (IMDb, else TMDb: [titleItems]) and their showtimes of the day.
class CinemaCard extends ConsumerWidget {
  const CinemaCard({super.key, required this.cinema, this.titleItems = const {}});

  final NearbyCinema cinema;
  final Map<TitleRef, MediaItem> titleItems;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    final radius = layout.size(VxRadius.card, tv: VxRadius.cardTv);
    final padding = layout.size(14, tv: 22);
    final site = cinema.ticketingUrl ?? cinema.website;
    final siteUri = site == null ? null : Uri.tryParse(site);
    final logoSize = layout.size(44, tv: 68);

    return Container(
      padding: EdgeInsets.all(padding),
      decoration: BoxDecoration(
        color: VxColors.surface,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: VxColors.surfaceHigh),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          VxFocusable(
            borderRadius: layout.size(12, tv: 18),
            focusScale: 1.02,
            semanticLabel: '${cinema.name}${cinema.where.isEmpty ? '' : ', ${cinema.where}'}',
            // The cinema's website (not on a TV: no browser).
            onPressed: siteUri == null || DeviceInfo.isTv ? null : () => ref.read(externalLinksProvider).open(siteUri),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(layout.size(10, tv: 16)),
                  child: SizedBox.square(
                    dimension: logoSize,
                    child: ColoredBox(
                      color: Colors.white,
                      child: NetImage(
                        url: cinema.logoUrl,
                        seed: cinema.name.hashCode,
                        fit: BoxFit.contain,
                        fallback: Center(
                          child: Text(
                            cinema.initials,
                            style: VxText.title(logoSize * 0.36, color: VxColors.text),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(width: layout.space(VxSpace.s)),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        cinema.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: VxText.title(layout.size(16, tv: 26)),
                      ),
                      if (cinema.where.isNotEmpty) ...[
                        SizedBox(height: layout.space(VxSpace.xxs) / 2),
                        Text(
                          cinema.where,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: VxText.body(layout.captionSize, color: VxColors.textSecondary),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          for (final film in cinema.films) ...[
            Padding(
              padding: EdgeInsets.symmetric(vertical: layout.space(VxSpace.s)),
              child: const Divider(height: 1, thickness: 1, color: VxColors.line),
            ),
            _FilmShowtimes(
              film: film,
              title: film.tmdbId == null ? null : titleItems[(type: MediaType.movie, id: film.tmdbId!)],
            ),
          ],
        ],
      ),
    );
  }
}

/// A film of a cinema: its poster, title, year, rating (a press opens « Notes », which asks the
/// other sites' ratings then, never per card), duration and genres; its showtimes below.
class _FilmShowtimes extends StatelessWidget {
  const _FilmShowtimes({required this.film, required this.title});

  final CinemaFilm film;
  final MediaItem? title;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final posterWidth = layout.size(56, tv: 92);
    final tmdbId = film.tmdbId;
    void openTitle() => context.push('/title/movie/$tmdbId');
    final titleRatings = title?.ratings ?? TitleRatings.none;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GestureDetector(
              onTap: tmdbId == null ? null : openTitle,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(VxRadius.poster * 0.8),
                child: SizedBox(
                  width: posterWidth,
                  height: posterWidth * 1.5,
                  child: NetImage(url: film.posterUrl, seed: film.title.hashCode),
                ),
              ),
            ),
            SizedBox(width: layout.space(VxSpace.s)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  VxFocusable(
                    borderRadius: layout.size(8, tv: 12),
                    focusScale: 1.02,
                    semanticLabel: film.title,
                    onPressed: tmdbId == null ? null : openTitle,
                    child: SizedBox(
                      width: double.infinity,
                      child: Text(
                        film.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: VxText.title(layout.size(15, tv: 24)),
                      ),
                    ),
                  ),
                  SizedBox(height: layout.space(VxSpace.xxs)),
                  TitleFacts(
                    rating: titleRatings.shown,
                    year: film.year,
                    summary: TitleSummary(
                      runtime: film.durationMin,
                      genres: film.genres,
                      ageRating: film.minAge,
                    ),
                    fontSize: layout.size(11, tv: 16),
                    spacing: layout.size(8, tv: 12),
                    gap: layout.size(4, tv: 6),
                    genreFontSize: layout.size(11, tv: 16),
                    badgeFontSize: layout.size(10, tv: 14),
                    onRatingTap: titleRatings.shown == null
                        ? null
                        : () => showAllRatings(
                            context,
                            ratings: titleRatings,
                            name: film.title,
                            title: tmdbId == null ? null : (type: MediaType.movie, id: tmdbId),
                          ),
                  ),
                ],
              ),
            ),

          ],
        ),
        SizedBox(height: layout.space(VxSpace.s)),
        FocusTraversalGroup(
          policy: vxTraversalPolicy,
          child: Wrap(
            spacing: layout.size(8, tv: 12),
            runSpacing: layout.size(8, tv: 12),
            children: [for (final showtime in film.showtimes) ShowtimeChip(showtime: showtime)],
          ),
        ),
      ],
    );
  }
}

/// A showtime: the time, then the version (« VOST ») and the room's format (« IMAX »). A press opens
/// the booking page (not on a TV).
class ShowtimeChip extends ConsumerWidget {
  const ShowtimeChip({super.key, required this.showtime});

  final CinemaShowtime showtime;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    final radius = layout.size(10, tv: 14);
    final version = showtime.versionLabel;
    final format = showtime.formatLabel;
    final booking = showtime.bookingUrl == null ? null : Uri.tryParse(showtime.bookingUrl!);
    final details = [?version, ?format].join(' · ');
    final spoken = [
      showtime.time.replaceAll(':', ' h '),
      ?showtime.versionName,
      ?format,
      if (booking != null && !DeviceInfo.isTv) 'réserver',
    ].join(', ');

    return VxFocusable(
      borderRadius: radius,
      semanticLabel: spoken,
      onPressed: booking == null || DeviceInfo.isTv ? null : () => ref.read(externalLinksProvider).open(booking),
      child: Container(
        constraints: BoxConstraints(minWidth: layout.size(64, tv: 104)),
        padding: EdgeInsets.symmetric(horizontal: layout.size(10, tv: 16), vertical: layout.size(6, tv: 10)),
        decoration: BoxDecoration(
          color: VxColors.surfaceHigh,
          borderRadius: BorderRadius.circular(radius),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              showtime.time,
              style: VxText.title(layout.size(15, tv: 24), weight: FontWeight.w700),
            ),
            if (details.isNotEmpty)
              Text(
                details,
                style: VxText.body(layout.size(11, tv: 17), weight: FontWeight.w600, color: VxColors.accent),
              ),
          ],
        ),
      ),
    );
  }
}
