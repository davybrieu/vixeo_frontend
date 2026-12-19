import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:vixeo/core/links.dart';
import 'package:vixeo/core/theme.dart';
import 'package:vixeo/core/widgets/focusable.dart';
import 'package:vixeo/features/catalog/catalog_repository.dart';
import 'package:vixeo/features/cinemas/cinema_screen.dart';
import 'package:vixeo/features/cinemas/cinemas.dart';

// The page of a cinema (developer's request, 19/12/2026): its details from MesSéances, a map, its
// week of showtimes and the cinemas near it. API: vixeo_backend/docs/cinemas.md.

class _RecordingLinks extends ExternalLinks {
  final opened = <Uri>[];

  @override
  Future<bool> open(Uri uri) async {
    opened.add(uri);
    return true;
  }
}

Finder _pressable(String label) =>
    find.byWidgetPredicate((widget) => widget is VxFocusable && widget.semanticLabel == label);

Map<String, dynamic> _details({String date = '2026-12-19', List<Map<String, dynamic>>? movies}) => {
  'id': 'ugc',
  'name': 'UGC Ciné Cité Les Halles',
  'address': '7 place de la Rotonde',
  'city': 'Paris',
  'postal_code': '75001',
  'lat': 48.8625,
  'lng': 2.3470,
  'distance_km': 1.4,
  'website': 'https://www.ugc.fr',
  'logo_url': null,
  'image': {'url': 'https://images.test/ugc.jpg', 'width': 1200, 'height': 800},
  'chain': 'UGC',
  'technologies': ['IMAX', 'DOLBY'],
  'formats': ['2D', '3D', 'IMAX'],
  'accepted_passes': ['UGC Illimité', 'Carte Pass'],
  'screens': null,
  'art_et_essai': null,
  'date': date,
  'dates': ['2026-12-19', '2026-12-21'],
  'movies':
      movies ??
      [
        {
          'id': 'm1',
          'title': 'Dune : Deuxième partie',
          'duration_min': 166,
          'tmdb_id': 693134,
          'genres': ['Science-fiction'],
          'showtimes': [
            {
              'id': 's1',
              'starts_at': '$date' 'T20:00:00',
              'time': '20:00',
              'version': 'VOSTFR',
              'format': 'IMAX',
              'is_3d': false,
              'room': 'Salle 1',
              'end_time': '23:05',
              'ads_minutes': 20,
              'booking_url': 'https://www.ugc.fr/reservation.html?id=s1',
            },
          ],
        },
      ],
  'neighbours': [
    {'id': 'mk2', 'name': 'MK2 Beaubourg', 'city': 'Paris', 'distance_km': 0.6, 'logo_url': null},
  ],
};

void main() {
  test('reads the page of a cinema: its equipment once each, its days and neighbours', () {
    final details = CinemaDetails.fromJson(_details(), from: (lat: 48.85, lng: 2.36));
    expect(details.cinema.name, 'UGC Ciné Cité Les Halles');
    expect(details.chain, 'UGC');
    expect(details.equipment, ['IMAX', 'Dolby', '3D']);
    expect(details.imageAspect, 1.5);
    expect(details.dates, [DateTime(2026, 12, 19), DateTime(2026, 12, 21)]);
    expect(details.neighbours.single.name, 'MK2 Beaubourg');
    expect(details.cinema.films.single.showtimes.single.endTime, '23:05');
    expect(cinemaFormatName('LASER_ULTRA'), 'Laser Ultra');
    expect(cinemaFormatName('2D'), isNull);
  });

  testWidgets('the page of a cinema: details, directions, a day of showtimes with their end, another day', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(430, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final links = _RecordingLinks();
    final asked = <String?>[];
    final router = GoRouter(
      initialLocation: CinemaScreen.location('ugc'),
      routes: [
        GoRoute(path: '/cinemas/:id', builder: (_, state) => CinemaScreen(id: state.pathParameters['id']!)),
        GoRoute(path: '/title/:type/:id', builder: (_, _) => const Scaffold(body: Text('Fiche'))),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          externalLinksProvider.overrideWithValue(links),
          titlesByIdProvider.overrideWith((ref, ids) async => const {}),
          cinemaDetailsProvider.overrideWith((ref, key) async {
            asked.add(key.$2);
            return CinemaDetails.fromJson(
              _details(date: key.$2 ?? '2026-12-19'),
              from: (lat: 48.85, lng: 2.36),
            );
          }),
        ],
        child: MaterialApp.router(theme: buildVixeoTheme(), routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    expect(asked, [null]);
    expect(find.text('UGC Ciné Cité Les Halles'), findsOneWidget);
    expect(find.text('UGC'), findsOneWidget);
    expect(find.text('7 place de la Rotonde, 75001 Paris · à 1,4 km'), findsOneWidget);
    expect(find.text('Équipements'), findsOneWidget);
    expect(find.text('Dolby'), findsOneWidget);
    expect(find.text('UGC Illimité'), findsOneWidget);
    // No web view in the tests (Linux): Google Maps opens instead.
    expect(find.text('Plan'), findsOneWidget);
    expect(find.text('Salle 1 · fin 23:05'), findsOneWidget);
    expect(find.text('MK2 Beaubourg'), findsOneWidget);

    await tester.tap(find.text('Itinéraire'));
    await tester.pumpAndSettle();
    expect(links.opened.single.path, '/maps/dir/');
    expect(links.opened.single.queryParameters['destination'], '48.8625,2.347');
    expect(links.opened.single.queryParameters['origin'], '48.85,2.36');

    await tester.tap(find.text('20:00'));
    await tester.pumpAndSettle();
    expect(links.opened.last, Uri.parse('https://www.ugc.fr/reservation.html?id=s1'));

    // Another day: only the films change.
    await tester.tap(find.text(cinemaDayLabel(DateTime(2026, 12, 21), DateTime.now())));
    await tester.pumpAndSettle();
    expect(asked.last, '2026-12-21');
    expect(find.text('UGC Ciné Cité Les Halles'), findsOneWidget);
    expect(_pressable('MK2 Beaubourg, 600 m · Paris'), findsOneWidget);
  });
}
