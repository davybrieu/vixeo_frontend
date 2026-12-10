import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:vixeo/core/links.dart';
import 'package:vixeo/core/local_store.dart';
import 'package:vixeo/core/theme.dart';
import 'package:vixeo/core/widgets/common.dart';
import 'package:vixeo/core/widgets/focusable.dart';
import 'package:vixeo/features/catalog/catalog_repository.dart';
import 'package:vixeo/features/catalog/models.dart'
    show MediaItem, MediaType, RatingSite, SiteRating, TitleDetails, TitleRatings;
import 'package:vixeo/features/cinemas/cinema_place_screen.dart';
import 'package:vixeo/features/cinemas/cinemas.dart';
import 'package:vixeo/features/search/search_filters.dart';
import 'package:vixeo/features/cinemas/cinemas_screen.dart';
import 'package:vixeo/features/cinemas/film_cinemas.dart';
import 'package:vixeo/features/cinemas/location.dart';

// « Sorties » (developer's request, 30/11/2026): the cinemas near the device's position (or a
// place chosen at the top right), with their logo, their films and their showtimes of the day
// with the version (VF, VOST…). The API's copy of MesSéances: vixeo_backend/docs/cinemas.md.

Finder _pressable(String label) =>
    find.byWidgetPredicate((widget) => widget is VxFocusable && widget.semanticLabel == label);

class _RecordingLinks extends ExternalLinks {
  final opened = <Uri>[];

  @override
  Future<bool> open(Uri uri) async {
    opened.add(uri);
    return true;
  }
}

/// The device's position: a point, or a refusal ([LocationProblem]).
class _Locator implements DeviceLocator {
  _Locator(this.result);

  Object result;
  int asked = 0;
  final settings = <LocationProblem>[];

  @override
  Future<GeoPoint> locate() async {
    asked++;
    final result = this.result;
    if (result is LocationProblem) throw LocationFailure(result);
    return result as GeoPoint;
  }

  @override
  Future<bool> openSettings(LocationProblem problem) async {
    settings.add(problem);
    return true;
  }

  @override
  Future<GeoPoint?> locateIfAllowed() async => result is GeoPoint ? result as GeoPoint : null;
}

Map<String, dynamic> _cinema({String id = 'ugc', String name = 'UGC Ciné Cité Les Halles', String? logo}) => {
  'id': id,
  'name': name,
  'address': '7 place de la Rotonde',
  'city': 'Paris',
  'postal_code': '75001',
  'distance_km': 1.1,
  'lat': 48.86,
  'lng': 2.35,
  'website': 'https://www.ugc.fr/cinema.html?id=10',
  'ticketing_url': null,
  'logo_url': logo,
  'art_et_essai': false,
  'screens': 27,
  'movies': [
    {
      'id': 'm1',
      'title': 'Dune : Deuxième partie',
      'original_title': 'Dune: Part Two',
      'year': 2024,
      'duration_min': 166,
      'director': 'Denis Villeneuve',
      'poster_url': null,
      'tmdb_id': 693134,
      'genres': ['Science-fiction', 'Aventure', 'Drame'],
      'min_age': 0,
      'showtimes': [
        {
          'id': 's1',
          'starts_at': '2026-11-30T16:30:00',
          'time': '16:30',
          'version': 'VOSTFR',
          'audio_language': 'en',
          'subtitle_language': 'fr',
          'format': 'IMAX',
          'is_3d': false,
          'room': 'Salle 1',
          'booking_url': 'https://www.ugc.fr/reservation.html?id=s1',
        },
        {
          'id': 's2',
          'starts_at': '2026-11-30T21:00:00',
          'time': '21:00',
          'version': 'VF',
          'audio_language': 'fr',
          'subtitle_language': null,
          'format': '2D',
          'is_3d': false,
          'room': null,
          'booking_url': null,
        },
      ],
    },
  ],
};

Map<String, dynamic> _page(List<Map<String, dynamic>> cinemas, {bool available = true, bool syncing = false}) => {
  'data': cinemas,
  'meta': {
    'page': 1,
    'total_pages': 1,
    'total_results': cinemas.length,
    'date': '2026-11-30',
    'radius_km': 20,
    'synced_at': null,
    'available': available,
    'syncing': syncing,
  },
};

class _Setup {
  _Setup(this.store, this.locator, this.links, this.asked, this.searched);

  final MemoryLocalStore store;
  final _Locator locator;
  final _RecordingLinks links;
  final List<NearbyQuery> asked;
  final List<String> searched;
}

Future<_Setup> _pump(
  WidgetTester tester, {
  Object position = (lat: 48.853, lng: 2.369),
  List<Map<String, dynamic>>? cinemas,
  bool available = true,
  bool syncing = false,
}) async {
  tester.view.physicalSize = const Size(430, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final store = MemoryLocalStore();
  final locator = _Locator(position);
  final links = _RecordingLinks();
  final asked = <NearbyQuery>[];
  final searched = <String>[];
  final router = GoRouter(
    initialLocation: CinemasScreen.location,
    routes: [
      GoRoute(path: CinemasScreen.location, builder: (_, _) => const Scaffold(body: CinemasScreen())),
      GoRoute(path: CinemaPlaceScreen.location, builder: (_, _) => const CinemaPlaceScreen()),
      GoRoute(path: '/title/:type/:id', builder: (_, state) => Scaffold(body: Text('Fiche ${state.pathParameters['id']}'))),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        localStoreProvider.overrideWithValue(store),
        deviceLocatorProvider.overrideWithValue(locator),
        externalLinksProvider.overrideWithValue(links),
        titlesByIdProvider.overrideWith((ref, ids) async => {
          (type: MediaType.movie, id: 693134): const MediaItem(
            id: 693134,
            type: MediaType.movie,
            title: 'Dune : Deuxième partie',
            ratings: TitleRatings(imdb: SiteRating(8.5, 120000), imdbId: 'tt15239678'),
          ),
        }),
        // The other sites: asked when « Notes » opens, never per card.
        externalRatingsProvider.overrideWith((ref, title) async => const {RatingSite.trakt: SiteRating(82, 1200)}),
        nearbyCinemasProvider.overrideWith((ref, query) async {
          asked.add(query);
          return CinemasPage.fromJson(_page(cinemas ?? [_cinema()], available: available, syncing: syncing));
        }),
        cinemaPlacesProvider.overrideWith((ref, search) async {
          searched.add(search);
          return [
            CinemaPlace.fromJson({
              'label': 'Paris 11e Arrondissement',
              'city': 'Paris',
              'postcode': '75011',
              'context': '75, Paris, Île-de-France',
              'type': 'municipality',
              'lat': 48.8592,
              'lng': 2.3800,
            }),
          ];
        }),
      ],
      child: MaterialApp.router(theme: buildVixeoTheme(), routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return _Setup(store, locator, links, asked, searched);
}

void main() {
  test('reads the cinemas of the API, their films and showtimes', () {
    final page = CinemasPage.fromJson(_page([_cinema()], available: false));
    expect(page.available, isFalse);
    expect(page.radiusKm, 20);
    final cinema = page.items.single;
    expect(cinema.name, 'UGC Ciné Cité Les Halles');
    expect(cinema.where, '7 place de la Rotonde · Paris');
    expect(cinema.initials, 'UC');
    final film = cinema.films.single;
    expect(film.tmdbId, 693134);
    expect(film.facts, '2 h 46 · Science-fiction · Aventure');
    final (first, second) = (film.showtimes[0], film.showtimes[1]);
    expect((first.time, first.versionLabel, first.formatLabel), ('16:30', 'VOSTFR', 'IMAX'));
    expect(first.versionName, 'version originale sous-titrée en français');
    // An ordinary 2D room: nothing to say.
    expect((second.versionLabel, second.formatLabel), ('VF', null));
    expect(const CinemaShowtime(id: 'x', time: '20:00', format: 'UNKNOWN', is3d: true).formatLabel, '3D');
    expect(const CinemaShowtime(id: 'x', time: '20:00', version: 'UNKNOWN').versionLabel, isNull);
  });

  test('distances, days and the date sent to the API', () {
    expect(formatDistance(0.846), '850 m');
    expect(formatDistance(1.14), '1,1 km');
    expect(formatDistance(12.6), '13 km');
    final now = DateTime(2026, 11, 30, 23, 50);
    final days = cinemaDays(now);
    expect(days, hasLength(7));
    expect([for (final day in days.take(3)) cinemaDayLabel(day, now)], ['Aujourd’hui', 'Demain', 'Mer. 2']);
    expect(cinemaDayName(days[2], now), 'mercredi 2 décembre');
    expect(cinemaDayName(days[0], now), 'aujourd’hui');
    expect(cinemaDateKey(days[1]), '2026-12-01');
    // Calendar days: the change of time in March keeps them.
    expect(cinemaDays(DateTime(2027, 3, 27, 12))[2], DateTime(2027, 3, 29));
  });

  testWidgets('the cinemas near the device, their films and showtimes; a showtime opens its booking', (tester) async {
    final setup = await _pump(tester);

    expect(setup.locator.asked, 1);
    expect(setup.asked.single.lat, 48.853);
    expect(setup.asked.single.date, cinemaDateKey(DateTime.now()));
    expect(setup.asked.single.radiusKm, 20);
    expect(find.text('Sorties au cinéma'), findsOneWidget);
    expect(find.text('Cinémas autour de votre position'), findsNothing);
    expect(_pressable('Filtres'), findsOneWidget);
    expect(find.text('Aujourd’hui'), findsNothing);
    expect(find.text('Demain'), findsNothing);
    expect(find.text('UGC Ciné Cité Les Halles'), findsOneWidget);
    // Folded at first (developer's request, 07/12/2026): a press on the card unfolds it.
    expect(find.text('16:30'), findsNothing);
    expect(find.text('Dune : Deuxième partie'), findsNothing);
    await tester.tap(find.text('UGC Ciné Cité Les Halles'));
    await tester.pumpAndSettle();
    expect(find.text('1,1 km'), findsNothing);
    expect(find.text('82'), findsNothing);
    expect(find.text('8,5'), findsOneWidget);
    expect(find.text('2024'), findsOneWidget);
    expect(find.text('2 h 46'), findsOneWidget);
    expect(find.text('Science-fiction · Aventure · Drame'), findsOneWidget);
    expect(find.text('Tous publics'), findsOneWidget);
    expect(find.text('2 h 46 · Science-fiction · Aventure'), findsNothing);
    // No logo: the initials.
    expect(find.text('UC'), findsOneWidget);
    expect(find.text('Dune : Deuxième partie'), findsOneWidget);
    expect(find.text('16:30'), findsOneWidget);
    expect(find.text('VOSTFR · IMAX'), findsOneWidget);
    expect(find.text('VF'), findsOneWidget);

    // The compact rating action opens the same ratings table as the title detail page.
    await tester.tap(find.text('8,5'));
    await tester.pumpAndSettle();
    expect(find.text('Notes'), findsOneWidget);
    expect(find.text('Dune : Deuxième partie'), findsWidgets);
    expect(find.text('82 / 100'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();


    await tester.tap(find.text('16:30'));
    await tester.pumpAndSettle();
    expect(setup.links.opened, [Uri.parse('https://www.ugc.fr/reservation.html?id=s1')]);

    // No booking link: nothing to press.
    expect(_pressable('21 h 00, version française'), findsOneWidget);
    await tester.tap(find.text('21:00'));
    await tester.pumpAndSettle();
    expect(setup.links.opened, hasLength(1));

    // The logo opens the cinema's website; a press on the card folds and unfolds it again.
    await tester.tap(find.text('UC'));
    await tester.pumpAndSettle();
    expect(setup.links.opened, hasLength(2));
    expect(setup.links.opened.last.host, 'www.ugc.fr');
    await tester.tap(find.text('UGC Ciné Cité Les Halles'));
    await tester.pumpAndSettle();
    expect(find.text('16:30'), findsNothing);
    expect(find.text('Dune : Deuxième partie'), findsNothing);
    await tester.tap(find.text('UGC Ciné Cité Les Halles'));
    await tester.pumpAndSettle();
    expect(find.text('16:30'), findsOneWidget);

    // The filter panel: the place, the radius and the day, nothing else.
    await tester.tap(_pressable('Filtres'));
    await tester.pumpAndSettle();
    expect(find.text('Lieu'), findsOneWidget);
    expect(find.text('Ma position'), findsOneWidget);
    expect(find.text('Rayon de recherche'), findsOneWidget);
    expect(find.text('Date'), findsOneWidget);
    expect(find.text('Genre'), findsNothing);
    expect(find.text('Note minimale'), findsNothing);
    await tester.tap(find.text('Appliquer'));
    await tester.pumpAndSettle();

    // The film: its page.
    await tester.tap(find.text('Dune : Deuxième partie'));
    await tester.pumpAndSettle();
    expect(find.text('Fiche 693134'), findsOneWidget);
  });

  testWidgets('no position: choose a place; it is kept and used', (tester) async {
    final setup = await _pump(tester, position: LocationProblem.denied);

    expect(find.text('Où êtes-vous ?'), findsOneWidget);
    expect(setup.asked, isEmpty);
    // « Autoriser »: asked again.
    await tester.tap(find.text('Autoriser'));
    await tester.pumpAndSettle();
    expect(setup.locator.asked, 2);

    await tester.tap(find.text('Choisir un lieu'));
    await tester.pumpAndSettle();
    expect(find.byType(CinemaPlaceScreen), findsOneWidget);
    expect(_pressable('Ma position, La position exacte de l’appareil, sélectionné'), findsOneWidget);

    // Two letters: nothing asked.
    await tester.enterText(find.byType(TextField), 'Pa');
    await tester.pump(const Duration(milliseconds: 400));
    expect(setup.searched, isEmpty);
    await tester.enterText(find.byType(TextField), 'Paris 11');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(setup.searched, ['Paris 11']);
    expect(find.text('75011 · 75, Paris, Île-de-France'), findsOneWidget);

    await tester.tap(find.text('Paris 11e Arrondissement'));
    await tester.pumpAndSettle();
    expect(find.byType(CinemaPlaceScreen), findsNothing);
    expect(find.text('Cinémas autour de Paris 11e Arrondissement'), findsNothing);
    expect(_pressable('Filtres'), findsOneWidget);
    expect((setup.asked.last.lat, setup.asked.last.lng), (48.8592, 2.38));
    expect(find.text('UGC Ciné Cité Les Halles'), findsOneWidget);
    final saved = jsonDecode(setup.store.values[CinemaPlaceSetting.key]!) as Map<String, dynamic>;
    expect(saved['label'], 'Paris 11e Arrondissement');

    // Back to « Ma position »: the device again.
    await tester.tap(_pressable('Filtres'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Modifier le lieu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ma position'));
    await tester.pumpAndSettle();
    expect(setup.store.values[CinemaPlaceSetting.key], isNull);
    expect(find.text('Où êtes-vous ?'), findsOneWidget);
  });

  testWidgets('location refused for good: the system settings', (tester) async {
    final setup = await _pump(tester, position: LocationProblem.deniedForever);

    await tester.tap(find.text('Ouvrir les réglages'));
    await tester.pumpAndSettle();
    expect(setup.locator.settings, [LocationProblem.deniedForever]);
    expect(setup.locator.asked, 2);
  });

  testWidgets('no cinema nearby: an empty state', (tester) async {
    await _pump(tester, cinemas: const []);
    expect(find.byType(EmptyState), findsOneWidget);
    expect(find.text('Aucun résultat'), findsOneWidget);
    expect(find.text('Aucun film ne correspond à ces filtres. Modifiez-les avec le bouton en haut à droite.'), findsOneWidget);
  });

  testWidgets('no showtimes on the server yet: an empty state', (tester) async {
    await _pump(tester, cinemas: const [], available: false);
    expect(find.text('Séances bientôt disponibles'), findsOneWidget);
  });

  testWidgets('a place copied for the first time: « Recherche des séances », and « Actualiser » asks again', (tester) async {
    final setup = await _pump(tester, cinemas: const [], syncing: true);
    expect(find.text('Recherche des séances'), findsOneWidget);
    expect(find.text('Aucun résultat'), findsNothing);
    final asked = setup.asked.length;

    await tester.tap(find.text('Actualiser'));
    await tester.pumpAndSettle();
    expect(setup.asked.length, greaterThan(asked));
  });

  // « Au cinéma près de chez vous » on a film's page (developer's request, 09/12/2026): the days of
  // the week it is shown nearby, not only today.
  Future<List<String>> pumpFilm(WidgetTester tester, {required List<int> days}) async {
    tester.view.physicalSize = const Size(430, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final asked = <String>[];
    final now = DateTime.now();
    final showing = [for (final d in days) cinemaDateKey(DateTime(now.year, now.month, now.day + d))];
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          externalLinksProvider.overrideWithValue(_RecordingLinks()),
          filmShowtimesProvider.overrideWith((ref, key) async {
            asked.add(key.$2);
            final page = _page(showing.contains(key.$2) ? [_cinema()] : []);
            (page['meta'] as Map<String, dynamic>)['dates'] = showing;
            return CinemasPage.fromJson(page);
          }),
        ],
        child: MaterialApp(
          theme: buildVixeoTheme(),
          home: const Scaffold(
            body: SingleChildScrollView(
              child: FilmCinemasSection(
                title: TitleDetails(id: 693134, type: MediaType.movie, title: 'Dune : Deuxième partie'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return asked;
  }

  testWidgets('a film\'s page: the cinemas near the device that show it this week, day by day', (tester) async {
    final now = DateTime.now();
    String key(int d) => cinemaDateKey(DateTime(now.year, now.month, now.day + d));
    // Not today: tomorrow and in 3 days.
    final asked = await pumpFilm(tester, days: [1, 3]);
    expect(find.text('Au cinéma près de chez vous'), findsOneWidget);
    // Only the days it is shown, the first one chosen.
    expect(find.text('Aujourd’hui'), findsNothing);
    expect(find.text('Demain'), findsOneWidget);
    expect(asked, [key(0), key(1)]);
    expect(find.text('UGC Ciné Cité Les Halles'), findsOneWidget);
    expect(find.text('1,1 km · 7 place de la Rotonde · Paris'), findsOneWidget);
    expect(find.byType(ShowtimeChip), findsNWidgets(2));
    // Not the film again: it is its page.
    expect(find.text('Dune : Deuxième partie'), findsNothing);

    await tester.tap(find.text(cinemaDayLabel(DateTime(now.year, now.month, now.day + 3), now)));
    await tester.pumpAndSettle();
    expect(asked.last, key(3));
    expect(find.byType(ShowtimeChip), findsNWidgets(2));
  });

  testWidgets('a film\'s page: no section when it is not shown nearby this week (or without a position)', (
    tester,
  ) async {
    await pumpFilm(tester, days: []);
    expect(find.text('Au cinéma près de chez vous'), findsNothing);
  });

  test('a card of the home row: the next showtime, « Nouveau », the number of cinemas, its showtimes', () {
    final now = DateTime(2026, 12, 10, 12, 30);
    expect(nextShowtimeLabel(DateTime(2026, 12, 10, 20, 30), now), 'Auj. 20:30');
    expect(nextShowtimeLabel(DateTime(2026, 12, 11, 14, 0), now), 'Demain 14:00');
    expect(nextShowtimeLabel(DateTime(2026, 12, 12, 9, 5), now), 'Sam. 09:05');
    final movie = NearbyMovie.fromJson({'tmdb_id': 1, 'cinemas_count': 3, 'next_showtime': '2026-12-10T20:30'});
    final fresh = nearbyMovieExtras(
      movie,
      MediaItem(id: 1, type: MediaType.movie, title: 'Nouveau film', date: DateTime(2026, 12, 9)),
      now,
    );
    expect((fresh.caption, fresh.query), ('Auj. 20:30', 'section=cinemas'));
    expect(fresh.badges, ['Nouveau', '3 cinémas']);
    final older = nearbyMovieExtras(
      NearbyMovie.fromJson({'tmdb_id': 2, 'cinemas_count': 1}),
      MediaItem(id: 2, type: MediaType.movie, title: 'Ancien', date: DateTime(2026, 11, 11)),
      now,
    );
    expect(older.caption, isNull);
    expect(older.badges, ['1 cinéma']);
  });

  test('« Voir tout » of the home row: every film shown nearby, 20 at a time, in the row\'s order', () async {
    final container = ProviderContainer(
      overrides: [
        nearbyMoviesProvider.overrideWith((ref) async => [for (var id = 1; id <= 25; id++) NearbyMovie(tmdbId: id)]),
        titlesByIdProvider.overrideWith(
          (ref, ids) async => {
            for (final id in ids.split(',').map((ref) => int.parse(ref.split(':').last)))
              (type: MediaType.movie, id: id): MediaItem(id: id, type: MediaType.movie, title: 'Film $id'),
          },
        ),
      ],
    );
    addTearDown(container.dispose);
    final first = await container.read(nearbyMoviesPageProvider((1, const SearchFilters())).future);
    expect(first.items.map((item) => item.id), [for (var id = 1; id <= 20; id++) id]);
    expect((first.totalPages, first.totalResults, first.hasMore), (2, 25, true));
    final second = await container.read(nearbyMoviesPageProvider((2, const SearchFilters())).future);
    expect(second.items.map((item) => item.id), [21, 22, 23, 24, 25]);
    expect(second.hasMore, isFalse);

    // Sorted (and filtered) by the app, every film first (developer's request, 10/12/2026).
    final az = await container.read(
      nearbyMoviesPageProvider((1, const SearchFilters(kind: SearchKind.movie, sort: SearchSort.title))).future,
    );
    expect(az.items.take(3).map((item) => item.title), ['Film 1', 'Film 10', 'Film 11']);
    expect(az.totalResults, 25);
  });

  test('the device\'s position is never asked for the home row nor a film\'s page', () async {
    final locator = _Locator((lat: 48.853, lng: 2.369));
    final container = ProviderContainer(overrides: [deviceLocatorProvider.overrideWithValue(locator)]);
    addTearDown(container.dispose);
    expect(await container.read(devicePositionProvider.future), (lat: 48.853, lng: 2.369));
    expect(locator.asked, 0);

    final refused = ProviderContainer(
      overrides: [deviceLocatorProvider.overrideWithValue(_Locator(LocationProblem.denied))],
    );
    addTearDown(refused.dispose);
    expect(await refused.read(devicePositionProvider.future), isNull);
  });
}
