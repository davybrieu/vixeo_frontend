import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/links.dart';
import '../../core/theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/focusable.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/tabs.dart';
import '../catalog/catalog_repository.dart';
import '../catalog/models.dart' show MediaItem, MediaType;
import 'cinemas.dart';
import 'cinemas_screen.dart' show CinemaFilmShowtimes, CinemaLogo;
import 'location.dart' show GeoPoint;
import 'map_embed_io.dart' if (dart.library.js_interop) 'map_embed_web.dart';

/// The page of a cinema (`/cinemas/:id`, developer's request, 19/12/2026: « le plus
/// d'informations possible »), opened from « Sorties au cinéma » and from the « Au cinéma » section
/// of a film: its photo, logo, name, chain, address and distance; « Itinéraire » and « Site du
/// cinéma »; its projection technologies and the cards it accepts; a Google Maps map with the way
/// from the place (or the device) to it; the days of the week it shows something and, for each,
/// its films with their showtimes (time, version, format, room, end; a press books); the cinemas
/// near it.
///
/// Everything comes from the API (its copy of MesSéances, vixeo_backend/docs/cinemas.md), which
/// gives neither phone, opening hours nor prices.
class CinemaScreen extends ConsumerStatefulWidget {
  const CinemaScreen({super.key, required this.id});

  final String id;

  static String location(String id) => '/cinemas/${Uri.encodeComponent(id)}';

  @override
  ConsumerState<CinemaScreen> createState() => _CinemaScreenState();
}

class _CinemaScreenState extends ConsumerState<CinemaScreen> {
  /// The day chosen (`Y-m-d`); null: the first day it has showtimes.
  String? _date;

  /// The page shown while another day loads (only its films change).
  CinemaDetails? _last;

  @override
  Widget build(BuildContext context) {
    final details = ref.watch(cinemaDetailsProvider((widget.id, _date)));
    final shown = details.value ?? _last;
    if (details.value != null) _last = details.value;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: shown == null
            ? AsyncView(
                value: details,
                onRetry: () => ref.invalidate(cinemaDetailsProvider((widget.id, _date))),
                data: (_) => const SizedBox.shrink(),
              )
            : _CinemaView(
                details: shown,
                loadingDay: details.isLoading,
                onDay: (day) => setState(() => _date = cinemaDateKey(day)),
              ),
      ),
    );
  }
}

class _CinemaView extends ConsumerWidget {
  const _CinemaView({required this.details, required this.loadingDay, required this.onDay});

  final CinemaDetails details;
  final bool loadingDay;
  final ValueChanged<DateTime> onDay;

  /// Google Maps' directions to the cinema, from where the device is (Google asks it).
  Uri? get _directions => details.lat == null || details.lng == null
      ? null
      : Uri.https('www.google.com', '/maps/dir/', {
          'api': '1',
          'destination': '${details.lat},${details.lng}',
          if (details.from != null) 'origin': '${details.from!.lat},${details.from!.lng}',
        });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    final cinema = details.cinema;
    final links = ref.read(externalLinksProvider);
    final site = cinema.website ?? cinema.ticketingUrl;
    final siteUri = site == null ? null : Uri.tryParse(site);
    final directions = _directions;
    final canOpen = !DeviceInfo.isTv;
    final gutter = layout.gutter;
    final maxWidth = layout.isPhone ? double.infinity : layout.tv(1200);
    final now = DateTime.now();

    // The IMDb (else TMDb) ratings of its films: one request.
    final refs = [
      for (final film in cinema.films)
        if (film.tmdbId != null) (type: MediaType.movie, id: film.tmdbId!),
    ];
    final titles = refs.isEmpty
        ? const <TitleRef, MediaItem>{}
        : ref.watch(titlesByIdProvider(titlesKey(refs))).value ?? const <TitleRef, MediaItem>{};

    Widget section(String title, List<Widget> children) => Padding(
      padding: EdgeInsets.only(top: layout.sectionGap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(title, padding: EdgeInsets.zero),
          SizedBox(height: layout.titleGap),
          ...children,
        ],
      ),
    );

    final where = [
      if (cinema.address != null && cinema.address!.isNotEmpty) cinema.address!,
      [?cinema.postalCode, ?cinema.city].join(' '),
    ].where((part) => part.trim().isNotEmpty).join(', ');
    final badges = [
      ?details.chain,
      if (details.artEtEssai == true) 'Art et essai',
      if (details.screens != null && details.screens! > 0) '${details.screens} salle${details.screens! > 1 ? 's' : ''}',
    ];

    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            CinemaLogo(cinema: cinema, size: layout.size(52, tv: 84)),
            SizedBox(width: layout.space(VxSpace.s)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    cinema.name,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: VxText.title(layout.size(24, tv: 44), weight: FontWeight.w800),
                  ),
                  if (badges.isNotEmpty) ...[
                    SizedBox(height: layout.space(VxSpace.xxs)),
                    Text(
                      badges.join(' · '),
                      style: VxText.body(layout.size(13, tv: 20), weight: FontWeight.w600, color: VxColors.accent),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        if (where.isNotEmpty || details.distanceKm != null) ...[
          SizedBox(height: layout.space(VxSpace.s)),
          _InfoLine(
            icon: Icons.place_outlined,
            text: [
              if (where.isNotEmpty) where,
              if (details.distanceKm != null) 'à ${formatDistance(details.distanceKm!)}',
            ].join(' · '),
          ),
        ],
        if (canOpen && (directions != null || siteUri != null)) ...[
          SizedBox(height: layout.space(VxSpace.m)),
          Wrap(
            spacing: layout.space(VxSpace.xs),
            runSpacing: layout.space(VxSpace.xs),
            children: [
              if (directions != null)
                VxButton(
                  label: 'Itinéraire',
                  icon: Icons.directions_rounded,
                  autofocus: true,
                  onPressed: () => links.open(directions),
                ),
              if (siteUri != null)
                VxButton(
                  label: 'Site du cinéma',
                  icon: Icons.language_rounded,
                  kind: VxButtonKind.secondary,
                  onPressed: () => links.open(siteUri),
                ),
            ],
          ),
        ],
      ],
    );

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        if (details.equipment.isNotEmpty)
          section('Équipements', [
            Wrap(
              spacing: layout.space(VxSpace.xs),
              runSpacing: layout.space(VxSpace.xs),
              children: [for (final name in details.equipment) _Chip(label: name)],
            ),
          ]),
        if (details.acceptedPasses.isNotEmpty)
          section('Cartes et abonnements acceptés', [
            for (final pass in details.acceptedPasses)
              Padding(
                padding: EdgeInsets.only(bottom: layout.space(VxSpace.xxs)),
                child: _InfoLine(icon: Icons.card_membership_rounded, text: pass),
              ),
          ]),
        if (details.lat != null && details.lng != null)
          section('Plan', [
            _CinemaMap(lat: details.lat!, lng: details.lng!, from: details.from, directions: directions),
          ]),
        section('Séances', [
          if (details.dates.isEmpty)
            const EmptyState(
              icon: Icons.theaters_outlined,
              title: 'Aucune séance cette semaine',
              message: 'Ce cinéma n’a pas encore publié de séances pour les 7 prochains jours.',
              fill: false,
            )
          else ...[
            VxTabs(
              labels: [for (final day in details.dates) cinemaDayLabel(day, now)],
              selected: details.dates
                  .indexWhere((day) => cinemaDateKey(day) == cinemaDateKey(details.date))
                  .clamp(0, details.dates.length - 1),
              onSelected: (i) => onDay(details.dates[i]),
            ),
            SizedBox(height: layout.space(VxSpace.s)),
            AnimatedOpacity(
              opacity: loadingDay ? 0.4 : 1,
              duration: const Duration(milliseconds: 150),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (cinema.films.isEmpty)
                    EmptyState(
                      icon: Icons.theaters_outlined,
                      title: 'Aucune séance',
                      message: 'Plus de séance ${cinemaDayName(details.date, now)}.',
                      fill: false,
                    ),
                  for (final (i, film) in cinema.films.indexed) ...[
                    if (i > 0)
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: layout.space(VxSpace.s)),
                        child: const Divider(height: 1, thickness: 1, color: VxColors.line),
                      ),
                    CinemaFilmShowtimes(
                      film: film,
                      title: film.tmdbId == null ? null : titles[(type: MediaType.movie, id: film.tmdbId!)],
                      showEnd: true,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ]),
        if (details.neighbours.isNotEmpty)
          section('Cinémas à proximité', [
            for (final (i, other) in details.neighbours.indexed) ...[
              if (i > 0) const Divider(height: 1, thickness: 1, color: VxColors.line),
              _NeighbourRow(cinema: other),
            ],
          ]),
        Padding(
          padding: EdgeInsets.only(top: layout.sectionGap),
          child: Text(
            'Informations et horaires fournis par les cinémas, via MesSéances.',
            textAlign: TextAlign.center,
            style: VxText.body(layout.captionSize, color: VxColors.textMuted),
          ),
        ),
      ],
    );

    final page = CustomScrollView(
      slivers: [
        SliverToBoxAdapter(child: _Banner(details: details)),
        SliverToBoxAdapter(
          child: Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth + 2 * gutter),
              child: Padding(padding: EdgeInsets.symmetric(horizontal: gutter), child: body),
            ),
          ),
        ),
        SliverToBoxAdapter(child: SizedBox(height: pageBottomPadding(context))),
      ],
    );

    // « Retour » stays at the top while the page scrolls under it.
    return Stack(
      children: [
        page,
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: VxFloatingBar(backAutofocus: DeviceInfo.isTv),
        ),
      ],
    );
  }
}

/// The photo of the cinema at the top of the page, fading into the page; without one, a jade
/// gradient with its logo.
class _Banner extends StatelessWidget {
  const _Banner({required this.details});

  final CinemaDetails details;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final height = layout.isPhone
        ? (width / 16 * 9).clamp(180.0, MediaQuery.sizeOf(context).height * 0.45)
        : layout.size(360, tv: 520);
    final fallback = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [VxColors.accent.withValues(alpha: 0.35), VxColors.background],
        ),
      ),
      child: Center(
        child: Opacity(
          opacity: 0.85,
          child: CinemaLogo(cinema: details.cinema, size: layout.size(72, tv: 120)),
        ),
      ),
    );

    return SizedBox(
      height: height,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (details.imageUrl == null)
            fallback
          else
            NetImage(url: details.imageUrl, seed: details.cinema.name.hashCode, fallback: fallback),
          // Into the page below.
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0, 0.55, 1],
                colors: [Color(0x55000000), Color(0x00000000), VxColors.background],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Google Maps' map with the way from [from] (the place chosen, else the device) to the cinema;
/// without a place, the cinema alone. Android, iOS and the web show it in the page; elsewhere
/// (Windows, TV) a card with « Ouvrir dans Google Maps » (none on a TV: no browser).
class _CinemaMap extends ConsumerWidget {
  const _CinemaMap({required this.lat, required this.lng, required this.from, required this.directions});

  final double lat;
  final double lng;
  final GeoPoint? from;
  final Uri? directions;

  /// Google Maps' embedded map, without a key: the way when [from] is known, else a pin.
  Uri get embedUri => from == null
      ? Uri.https('maps.google.com', '/maps', {'q': '$lat,$lng', 'z': '15', 'hl': 'fr', 'output': 'embed'})
      : Uri.https('maps.google.com', '/maps', {
          'saddr': '${from!.lat},${from!.lng}',
          'daddr': '$lat,$lng',
          'hl': 'fr',
          'output': 'embed',
        });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    final radius = BorderRadius.circular(layout.size(VxRadius.card, tv: VxRadius.cardTv));
    final links = ref.read(externalLinksProvider);
    final open = Uri.https('www.google.com', '/maps/search/', {'api': '1', 'query': '$lat,$lng'});

    if (canEmbedMap && !DeviceInfo.isTv) {
      return Semantics(
        label: from == null ? 'Plan du cinéma' : 'Plan : le chemin jusqu’au cinéma',
        child: ClipRRect(
          borderRadius: radius,
          child: AspectRatio(
            aspectRatio: layout.isPhone ? 4 / 3 : 16 / 7,
            child: ColoredBox(color: VxColors.surface, child: buildMapEmbed(embedUri, onExternal: links.open)),
          ),
        ),
      );
    }
    return Container(
      padding: EdgeInsets.all(layout.size(16, tv: 26)),
      decoration: BoxDecoration(
        color: VxColors.surface,
        borderRadius: radius,
        border: Border.all(color: VxColors.surfaceHigh),
      ),
      child: Row(
        children: [
          Icon(Icons.map_outlined, size: layout.size(32, tv: 52), color: VxColors.accent),
          SizedBox(width: layout.space(VxSpace.s)),
          Expanded(
            child: Text(
              DeviceInfo.isTv
                  ? 'Le plan s’ouvre dans Vixeo sur votre téléphone.'
                  : 'Voir le cinéma et le chemin pour y aller dans Google Maps.',
              style: VxText.body(layout.size(14, tv: 22), color: VxColors.textSecondary),
            ),
          ),
          if (!DeviceInfo.isTv) ...[
            SizedBox(width: layout.space(VxSpace.s)),
            VxButton(
              label: 'Ouvrir',
              icon: Icons.open_in_new_rounded,
              kind: VxButtonKind.secondary,
              dense: true,
              onPressed: () => links.open(directions ?? open),
            ),
          ],
        ],
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: layout.size(18, tv: 28), color: VxColors.textSecondary),
        SizedBox(width: layout.space(VxSpace.xs)),
        Expanded(
          child: Text(text, style: VxText.body(layout.size(14, tv: 22), color: VxColors.textSecondary)),
        ),
      ],
    );
  }
}

/// « IMAX », « Dolby »: a projection technology or format of the cinema.
class _Chip extends StatelessWidget {
  const _Chip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: layout.size(12, tv: 18), vertical: layout.size(6, tv: 10)),
      decoration: BoxDecoration(
        color: VxColors.surfaceHigh,
        borderRadius: BorderRadius.circular(layout.size(10, tv: 14)),
      ),
      child: Text(label, style: VxText.body(layout.size(13, tv: 20), weight: FontWeight.w700)),
    );
  }
}

/// A cinema near it: logo, name, town and distance; a press opens its page.
class _NeighbourRow extends StatelessWidget {
  const _NeighbourRow({required this.cinema});

  final NeighbourCinema cinema;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final line = [formatDistance(cinema.distanceKm), ?cinema.city].join(' · ');
    return VxFocusable(
      borderRadius: layout.size(10, tv: 14),
      focusScale: 1.02,
      semanticLabel: '${cinema.name}, $line',
      onPressed: () => context.push(CinemaScreen.location(cinema.id)),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: layout.space(VxSpace.s)),
        child: Row(
          children: [
            CinemaLogo(cinema: cinema.asNearby, size: layout.size(36, tv: 56)),
            SizedBox(width: layout.space(VxSpace.s)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    cinema.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: VxText.title(layout.size(15, tv: 24)),
                  ),
                  Text(line, style: VxText.body(layout.captionSize, color: VxColors.textSecondary)),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: layout.size(22, tv: 32), color: VxColors.textSecondary),
          ],
        ),
      ),
    );
  }
}
