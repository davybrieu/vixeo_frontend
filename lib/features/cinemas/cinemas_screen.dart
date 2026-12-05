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
import '../catalog/models.dart' show MediaItem, MediaType, Paged, RatingSite, SiteRating, TitleRatings;
import '../ratings/ratings_sheet.dart' show CompactTitleRatings;
import '../catalog/paging.dart';
import '../search/filter_bar.dart' show FilterBar, FilterChipButton;
import 'cinema_place_screen.dart';
import 'cinemas.dart';
import 'location.dart';

/// « Sorties » (tab, `/releases`; developer's request, 30/11/2026): the cinemas near a place, the
/// nearest first, each with its logo, its films and their showtimes of the day (« 20:30 · VOST »).
/// At the top right, the place (`/releases/place`): the device's exact position by default, or a
/// town or an address. Under the title, the day (today and the 6 days after it). A press on a
/// showtime opens its booking page (not on a TV), on a film its page in Vixeo.
///
/// The showtimes come from the API (its copy of MesSéances, vixeo_backend/docs/cinemas.md),
/// 20 cinemas at a time, the next ones while scrolling.
class CinemasScreen extends ConsumerStatefulWidget {
  const CinemasScreen({super.key});

  static const location = '/releases';

  @override
  ConsumerState<CinemasScreen> createState() => _CinemasScreenState();
}

class _CinemasScreenState extends ConsumerState<CinemasScreen> {
  DateTime? _day;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final now = DateTime.now();
    final days = cinemaDays(now);
    // A day kept from yesterday (the page stayed open past midnight): today.
    final day = days.contains(_day) ? _day! : days.first;
    final origin = ref.watch(cinemaOriginProvider);
    final place = ref.watch(cinemaPlaceSettingProvider).value;
    final placeLabel = place?.label ?? 'Ma position';

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          VxPageHeader(
            title: 'Sorties',
            actions: [
              VxHeaderAction(
                icon: place == null ? Icons.my_location_rounded : Icons.location_on_outlined,
                label: 'Lieu : $placeLabel. Changer de lieu',
                onPressed: () => context.push(CinemaPlaceScreen.location),
              ),
            ],
            filters: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: layout.gutter),
                  child: Text(
                    place == null ? 'Cinémas autour de votre position' : 'Cinémas autour de ${place.label}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: VxText.body(layout.bodySize, color: VxColors.textSecondary),
                  ),
                ),
                SizedBox(height: layout.space(VxSpace.xs)),
                FilterBar(
                  child: FilterBar.chips(layout, [
                    for (final option in days)
                      FilterChipButton(
                        label: cinemaDayLabel(option, now),
                        semanticLabel: 'Séances ${cinemaDayName(option, now)}',
                        selected: option == day,
                        onPressed: () => setState(() => _day = option),
                      ),
                  ]),
                ),
              ],
            ),
          ),
          Expanded(
            // The error first: one keeps the place before it (Riverpod), which is not where to look.
            child: switch (origin) {
              AsyncValue(error: final LocationFailure failure) => _NoPosition(problem: failure.problem),
              AsyncValue(:final error?) => ErrorPanel(error: error, onRetry: () => ref.invalidate(cinemaOriginProvider)),
              AsyncValue(value: final found?) => _CinemaList(origin: found, day: day),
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

/// The cinemas near [origin] on [day], 20 at a time.
class _CinemaList extends ConsumerWidget {
  const _CinemaList({required this.origin, required this.day});

  final CinemaOrigin origin;
  final DateTime day;

  FutureProvider<Paged<NearbyCinema>> _page(int page) =>
      nearbyCinemasProvider((lat: origin.lat, lng: origin.lng, date: cinemaDateKey(day), page: page));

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
        key: ValueKey('${origin.lat},${origin.lng},${cinemaDateKey(day)}'),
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
                        'Aucun cinéma à moins de ${meta?.radiusKm ?? 20} km ne projette de film '
                        '${cinemaDayName(day, now)}. Choisissez un autre jour ou un autre lieu.',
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
          final filmRefs = [
            for (final cinema in pages.items)
              for (final film in cinema.films)
                if (film.tmdbId != null) (type: MediaType.movie, id: film.tmdbId!),
          ];
          final ratingsKey = titlesKey(filmRefs);
          final titleItems = ref.watch(titlesByIdProvider(ratingsKey)).value ?? const <TitleRef, MediaItem>{};
          final externalRatings = ref.watch(externalRatingsByIdProvider(ratingsKey)).value ??
              const <TitleRef, Map<RatingSite, SiteRating>>{};
          final count = pages.items.length;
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
              return Padding(
                padding: EdgeInsets.only(bottom: layout.listGap),
                child: CinemaCard(cinema: pages.items[index], titleItems: titleItems, externalRatings: externalRatings),
              );
            },
          );
        },
      ),
    );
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
/// MDBList ratings and their showtimes of the day.
class CinemaCard extends ConsumerWidget {
  const CinemaCard({super.key, required this.cinema, this.titleItems = const {}, this.externalRatings = const {}});

  final NearbyCinema cinema;
  final Map<TitleRef, MediaItem> titleItems;
  final Map<TitleRef, Map<RatingSite, SiteRating>> externalRatings;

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
              title: film.tmdbId == null ? null : titleItems[(MediaType.movie, film.tmdbId!)],
              externalRatings: film.tmdbId == null
                  ? const {}
                  : externalRatings[(MediaType.movie, film.tmdbId!)] ?? const {},
            ),
          ],
        ],
      ),
    );
  }
}

/// A film of a cinema: its poster, title and MDBList ratings, then showtimes below the poster.
class _FilmShowtimes extends StatelessWidget {
  const _FilmShowtimes({required this.film, required this.title, required this.externalRatings});

  final CinemaFilm film;
  final MediaItem? title;
  final Map<RatingSite, SiteRating> externalRatings;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final posterWidth = layout.size(56, tv: 92);
    final tmdbId = film.tmdbId;
    void openTitle() => context.push('/title/movie/$tmdbId');
    final facts = film.facts;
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
              child: VxFocusable(
                borderRadius: layout.size(8, tv: 12),
                focusScale: 1.02,
                semanticLabel: facts.isEmpty ? film.title : '${film.title}, $facts',
                onPressed: tmdbId == null ? null : openTitle,
                child: SizedBox(
                  width: double.infinity,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        film.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: VxText.title(layout.size(15, tv: 24)),
                      ),
                      if (titleRatings.shown != null || externalRatings.isNotEmpty) ...[
                        SizedBox(height: layout.space(VxSpace.xxs)),
                        CompactTitleRatings(
                          ratings: titleRatings,
                          externalRatings: externalRatings,
                          name: film.title,
                          title: (type: MediaType.movie, id: tmdbId!),
                          fontSize: layout.size(11, tv: 16),
                        ),
                      ],
                      if (film.durationLabel case final duration?) ...[
                        SizedBox(height: layout.space(VxSpace.xxs) / 2),
                        Text(
                          duration,
                          style: VxText.body(layout.captionSize, color: VxColors.textSecondary),
                        ),
                      ],
                      if (film.genresLabel case final genres?) ...[
                        SizedBox(height: layout.size(2, tv: 4)),
                        Text(
                          genres,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: VxText.body(layout.captionSize, color: VxColors.textSecondary),
                        ),
                      ],
                      if (film.minAge case final age? when age > 0) ...[
                        SizedBox(height: layout.size(2, tv: 4)),
                        Text(
                          'Dès $age ans',
                          style: VxText.body(layout.captionSize, color: VxColors.textSecondary),
                        ),
                      ],
                    ],
                  ),
                ),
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
