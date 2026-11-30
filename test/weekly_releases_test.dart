import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:vixeo/core/theme.dart';
import 'package:vixeo/features/catalog/weekly_releases.dart';
import 'package:vixeo/features/catalog/weekly_releases_screen.dart';

// « Sorties »: the releases of a week, day by day; the week and the type change what the API is
// asked; a press on a release opens its title page.

void main() {
  testWidgets('« Sorties »: the week, its days and its releases; a release opens its title', (tester) async {
    tester.view.physicalSize = const Size(430, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final now = DateTime.now();
    final monday = DateTime(now.year, now.month, now.day - now.weekday + 1);
    final asked = <({DateTime from, DateTime to, String type})>[];
    final opened = <String>[];
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const Scaffold(body: WeeklyReleasesScreen())),
        GoRoute(
          path: '/title/:type/:id',
          builder: (_, state) {
            opened.add(state.uri.path);
            return const Scaffold(body: Text('Fiche'));
          },
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          weeklyReleasesProvider.overrideWith((ref, range) async {
            asked.add(range);
            if (range.from != monday) return const <WeeklyRelease>[];
            return [
              WeeklyRelease(
                type: 'movie',
                tmdbId: 550,
                title: 'Fight Club',
                releaseDate: monday,
                releaseType: 'Cinéma',
                countryCode: 'FR',
              ),
            ];
          }),
        ],
        child: MaterialApp.router(theme: buildVixeoTheme(), routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sorties'), findsOneWidget);
    expect(asked.last.from, monday);
    expect(asked.last.to, DateTime(monday.year, monday.month, monday.day + 6));
    expect(asked.last.type, 'all');
    expect(find.text('Fight Club'), findsOneWidget);
    expect(find.text('FILM'), findsOneWidget);
    expect(find.text('Cinéma · FR'), findsOneWidget);

    // The type is asked to the API.
    await tester.tap(find.text('Films'));
    await tester.pumpAndSettle();
    expect(asked.last.type, 'movie');
    await tester.tap(find.text('Tout'));
    await tester.pumpAndSettle();

    // A release opens its title page.
    await tester.tap(find.text('Fight Club'));
    await tester.pumpAndSettle();
    expect(opened, ['/title/movie/550']);
    router.go('/');
    await tester.pumpAndSettle();

    // The next week: calendar days (the same on a change of summer time), nothing announced.
    await tester.tap(find.bySemanticsLabel('Semaine suivante'));
    await tester.pumpAndSettle();
    expect(asked.last.from, DateTime(monday.year, monday.month, monday.day + 7));
    expect(find.text('Aucune sortie cette semaine'), findsOneWidget);

    // Back to this week.
    await tester.tap(find.bySemanticsLabel('Cette semaine'));
    await tester.pumpAndSettle();
    expect(find.text('Fight Club'), findsOneWidget);
  });
}
