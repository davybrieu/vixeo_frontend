import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:vixeo/core/countries.dart';
import 'package:vixeo/core/local_store.dart';
import 'package:vixeo/core/theme.dart';
import 'package:vixeo/core/widgets/common.dart';
import 'package:vixeo/core/widgets/focusable.dart';
import 'package:vixeo/features/catalog/models.dart';
import 'package:vixeo/features/catalog/title_shortcuts.dart';
import 'package:vixeo/features/catalog/where_to_watch.dart';

// « Où regarder » (developer's request, 30/11/2026): the flag of the country at the top right, the
// countries with their flags on their own page, « Aucune plateforme » as an EmptyState.

Finder _pressable(String label) =>
    find.byWidgetPredicate((widget) => widget is VxFocusable && widget.semanticLabel == label);

Future<(MemoryLocalStore, List<String>)> _pump(WidgetTester tester, {bool elsewhere = false}) async {
  tester.view.physicalSize = const Size(430, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final store = MemoryLocalStore();
  final asked = <String>[];
  final router = GoRouter(
    initialLocation: '/title/movie/550/where-to-watch',
    routes: [
      GoRoute(
        path: '/title/:type/:id/where-to-watch',
        builder: (_, _) => const TitleInfoScreen(type: MediaType.movie, id: 550, section: TitleInfoSection.providers),
      ),
      GoRoute(path: WatchCountryScreen.location, builder: (_, _) => const WatchCountryScreen()),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        localStoreProvider.overrideWithValue(store),
        automaticCountryProvider.overrideWithValue('FR'),
        watchProvidersProvider.overrideWith((ref, key) async {
          asked.add(key.$3);
          // Only in the United States.
          return {
            'country': key.$3,
            'link': null,
            'flatrate': [
              if (key.$3 == 'US') {'provider_id': 8, 'provider_name': 'Netflix', 'logo_url': null},
            ],
            'free': const [],
            'ads': const [],
            'rent': const [],
            'buy': const [],
            // « Streaming ailleurs »: given by the API only where there is nothing.
            if (elsewhere && key.$3 != 'US')
              'elsewhere': [
                {
                  'country': 'US',
                  'providers': [
                    {'provider_id': 8, 'provider_name': 'Netflix', 'logo_url': null},
                  ],
                },
                {
                  'country': 'BE',
                  'providers': [
                    {'provider_id': 8, 'provider_name': 'Netflix', 'logo_url': null},
                    {'provider_id': 300, 'provider_name': 'Pluto TV', 'logo_url': null},
                  ],
                },
              ],
          };
        }),
      ],
      child: MaterialApp.router(theme: buildVixeoTheme(), routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return (store, asked);
}

void main() {
  test('every country, by its French name, in alphabetical order, each with its flag', () {
    expect(countryNames.length, greaterThanOrEqualTo(249));
    expect(countryNames['FR'], 'France');
    expect(countryNames['US'], 'États-Unis');
    final names = countryNames.values.map(foldCountryName).toList();
    expect(names, [...names]..sort());
    expect(flagAsset('FR'), 'assets/images/flags/fr.png');
    expect(foldCountryName('Îles Åland'), 'iles aland');
    expect(foldCountryName('Côte d’Ivoire'), "cote d'ivoire");
  });

  testWidgets('nowhere in this country: the empty state, the flag at the top right', (tester) async {
    final (_, asked) = await _pump(tester);

    // The title of the page only: no second « Où regarder ».
    expect(find.text('Où regarder'), findsOneWidget);
    expect(find.byType(EmptyState), findsOneWidget);
    expect(find.text('Aucune plateforme'), findsOneWidget);
    expect(_pressable('Pays : France. Changer de pays'), findsOneWidget);
    expect(find.byType(CountryFlag), findsOneWidget);
    expect(asked, ['FR']);
  });

  testWidgets('nowhere in this country: where else it streams, a press shows that country', (tester) async {
    final (store, asked) = await _pump(tester, elsewhere: true);

    expect(find.byType(EmptyState), findsNothing);
    expect(find.text('Aucune plateforme dans ce pays (France).'), findsOneWidget);
    expect(find.text('STREAMING AILLEURS'), findsOneWidget);
    // In alphabetical order of their French names, each with its flag and its platforms.
    final belgium = _pressable('Belgique : Netflix, Pluto TV. Choisir ce pays');
    final us = _pressable('États-Unis : Netflix. Choisir ce pays');
    expect(belgium, findsOneWidget);
    expect(us, findsOneWidget);
    expect(tester.getTopLeft(belgium).dy, lessThan(tester.getTopLeft(us).dy));
    expect(find.byType(CountryFlag), findsNWidgets(3));
    expect(find.text('Données fournies par JustWatch'), findsOneWidget);

    await tester.tap(us);
    await tester.pumpAndSettle();
    expect(store.values[WatchCountrySetting.key], 'US');
    expect(asked.last, 'US');
    expect(find.text('ABONNEMENT'), findsOneWidget);
    expect(find.text('Netflix'), findsOneWidget);
    expect(_pressable('Pays : États-Unis. Changer de pays'), findsOneWidget);
  });

  testWidgets('the flag opens the countries; one chosen is kept and shown', (tester) async {
    final (store, asked) = await _pump(tester);

    await tester.tap(_pressable('Pays : France. Changer de pays'));
    await tester.pumpAndSettle();
    expect(find.byType(WatchCountryScreen), findsOneWidget);
    expect(find.text('Pays'), findsOneWidget);
    expect(find.text('Automatique (France)'), findsOneWidget);
    expect(_pressable('Automatique (France), sélectionné'), findsOneWidget);
    expect(find.text('Afghanistan'), findsOneWidget);
    expect(find.byType(CountryFlag), findsWidgets);

    // Found without its accents.
    await tester.enterText(find.byType(TextField), 'etats');
    await tester.pumpAndSettle();
    expect(find.text('Afghanistan'), findsNothing);
    expect(find.text('États-Unis'), findsOneWidget);
    await tester.tap(find.text('États-Unis'));
    await tester.pumpAndSettle();

    // Back on « Où regarder », for the United States.
    expect(find.byType(WatchCountryScreen), findsNothing);
    expect(store.values[WatchCountrySetting.key], 'US');
    expect(asked.last, 'US');
    expect(find.text('Netflix'), findsOneWidget);
    expect(find.text('ABONNEMENT'), findsOneWidget);
    expect(_pressable('Pays : États-Unis. Changer de pays'), findsOneWidget);
  });

  testWidgets('a search that finds nothing says so', (tester) async {
    await _pump(tester);
    await tester.tap(_pressable('Pays : France. Changer de pays'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('Aucun pays'), findsOneWidget);
  });
}
