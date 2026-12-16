import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vixeo/app.dart';
import 'package:vixeo/core/theme.dart';
import 'package:vixeo/core/widgets/focusable.dart';
import 'package:vixeo/features/catalog/catalog_repository.dart';
import 'package:vixeo/features/catalog/models.dart';
import 'package:vixeo/features/catalog/widgets.dart';
import 'package:vixeo/features/library/library.dart';
import 'package:vixeo/features/search/filter_bar.dart';
import 'package:vixeo/features/search/search_filters.dart';
import 'package:vixeo/features/search/search_screen.dart';
import 'package:vixeo/features/social/social_repository.dart';

class EmptyLibrary extends LibraryController {
  @override
  Future<LibraryState> build() async => const LibraryState({});
}

const drama = Genre(18, 'Drame');
const horror = Genre(27, 'Horreur');
const scifiTv = Genre(10765, 'Science-Fiction & Fantastique');

final genres = {
  MediaType.movie: const [Genre(28, 'Action'), drama, horror],
  MediaType.tv: const [drama, scifiTv],
};

MediaItem title(int id, String name, MediaType type) =>
    MediaItem(id: id, type: type, title: name, overview: 'Résumé de $name', year: 2020);

/// Fake API: records every request of titles and searches.
class FakeCatalog {
  final titleQueries = <TitleQuery>[];
  final searches = <(String, SearchFilters)>[];
  int totalPages = 1;

  Paged<MediaItem> titles(TitleQuery q) {
    titleQueries.add(q);
    final type = q.type;
    final base = type == MediaType.movie ? 100 : 200;
    final items = [
      for (var i = 0; i < 20; i++)
        title(
          base + (q.page - 1) * 20 + i,
          '${type == MediaType.movie ? 'Film' : 'Série'} ${q.page}-$i${q.filters.genre == null ? '' : ' ${q.filters.genre!.name}'}',
          type,
        ),
    ];
    return Paged(items: items, page: q.page, totalPages: totalPages);
  }

  SearchResults search((String, SearchFilters) key) {
    searches.add(key);
    // Nothing is called "introuvable".
    if (key.$1 == 'introuvable') return const SearchResults(movies: [], shows: [], people: []);
    // Only a film is called "rocky".
    if (key.$1 == 'rocky') return SearchResults(movies: [title(1, 'Rocky', MediaType.movie)], shows: const [], people: const []);
    return SearchResults(
      movies: [title(1, 'Orbite ${key.$1}', MediaType.movie), title(2, 'Le Phare', MediaType.movie)],
      shows: [title(3, 'Les Veilleurs', MediaType.tv)],
      people: key.$2.hasTitleFilters ? const [] : const [Person(id: 9, name: 'Alma Meyer')],
    );
  }
}

/// The search page.
Future<FakeCatalog> pumpSearch(
  WidgetTester tester, {
  Size size = const Size(390, 844),
  int totalPages = 1,
  List<SocialProfile> accounts = const [],
}) async {
  final fake = FakeCatalog()..totalPages = totalPages;
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        allGenresProvider.overrideWith((ref) async => genres),
        titlesProvider.overrideWith((ref, q) async => fake.titles(q)),
        searchProvider.overrideWith((ref, key) async => fake.search(key)),
        socialSearchProvider.overrideWith((ref, query) async => accounts),
        peopleProvider.overrideWith((ref, key) async => const Paged(items: [Person(id: 9, name: 'Alma Meyer')])),
        homeProvider.overrideWith(
          (ref) async => Home(featured: [title(50, 'Tendance tout', MediaType.movie)], sections: []),
        ),
        titleProvider.overrideWith(
          (ref, key) async => TitleDetails(id: key.$2, type: key.$1, title: 'Titre ${key.$2}', genres: const [drama]),
        ),
        libraryProvider.overrideWith(EmptyLibrary.new),
      ],
      child: MaterialApp(
        shortcuts: remoteShortcuts,
        actions: remoteActions,
        theme: buildVixeoTheme(),
        home: const Scaffold(body: SearchScreen()),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return fake;
}

Future<void> typeQuery(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pump(const Duration(milliseconds: 450));
  await tester.pumpAndSettle();
}

/// A chip of the filter bar, scrolled into view first (the bar scrolls sideways on a phone).
/// The vertical scroll of the page (not a row's).
final pageScroll = find.descendant(of: find.byType(CustomScrollView), matching: find.byType(Scrollable)).first;

/// No type chips any more (always « Tout », developer's request, 09/12/2026): « Voir tout » of a
/// section of « Tout » ([label]: Films, Séries, Personnes, Comptes), or its back arrow (« Tout »).
Future<void> tapChip(WidgetTester tester, String label) async {
  if (label == 'Tout') {
    await tester.tap(find.byWidgetPredicate((w) => w is VxFocusable && w.semanticLabel == 'Retour'));
    await tester.pumpAndSettle();
    return;
  }
  final button = find.byWidgetPredicate((w) => w is VxFocusable && w.semanticLabel == 'Voir tout : $label');
  await tester.scrollUntilVisible(button, 200, scrollable: pageScroll);
  await tester.tap(button);
  await tester.pumpAndSettle();
}

/// A button at the top right of the page (« Filtrer », « Trier : … »), by the start of its label.
Finder headerAction(String prefix) =>
    find.byWidgetPredicate((w) => w is VxFocusable && (w.semanticLabel ?? '').startsWith(prefix));

/// « Filtrer », then its line [item] (« Genre », « Années »…).
Future<void> openFilter(WidgetTester tester, String item) async {
  await tester.tap(headerAction('Filtrer'));
  await tester.pumpAndSettle();
  await tester.tap(find.textContaining('$item :').last);
  await tester.pumpAndSettle();
}

/// « Filtrer » stays open after a choice (developer's request, 09/12/2026): a tap outside closes it.
Future<void> closeFilterMenu(WidgetTester tester) async {
  if (find.text('Filtrer').evaluate().isEmpty) return;
  await tester.tapAt(const Offset(4, 4));
  await tester.pumpAndSettle();
}

/// « Réinitialiser les filtres » of « Filtrer ».
Future<void> resetFilters(WidgetTester tester) async {
  await tester.tap(headerAction('Filtrer'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Réinitialiser les filtres'));
  await tester.pumpAndSettle();
  await closeFilterMenu(tester);
}

/// [option] of « Trier » ([chip] « Tri : ») or of a line of « Filtrer ».
Future<void> choose(WidgetTester tester, String chip, String option) async {
  if (chip == 'Tri :') {
    await tester.tap(headerAction('Trier'));
    await tester.pumpAndSettle();
  } else {
    await openFilter(tester, chip);
  }
  await tester.tap(find.text(option).last);
  await tester.pumpAndSettle();
  if (chip != 'Tri :') await closeFilterMenu(tester);
}

/// Opens the two-thumb slider of [chip] and moves its thumbs with the arrow keys, like a remote:
/// [start] steps for the start thumb (it has the focus first), then OK and [end] steps for the end
/// one (negative: to the left); then « Appliquer ».
Future<void> slide(WidgetTester tester, String chip, {int start = 0, int end = 0}) async {
  await openFilter(tester, chip);
  Future<void> press(int steps) async {
    for (var i = 0; i < steps.abs(); i++) {
      await tester.sendKeyEvent(steps > 0 ? LogicalKeyboardKey.arrowRight : LogicalKeyboardKey.arrowLeft);
      await tester.pump();
    }
  }

  await press(start);
  if (end != 0) {
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await press(end);
  }
  await tester.tap(find.text('Appliquer'));
  await tester.pumpAndSettle();
  await closeFilterMenu(tester);
}

void main() {
  group('SearchFilters', () {
    test('sends only what differs from the default order', () {
      expect(const SearchFilters().query(withText: false).values.whereType<Object>(), isEmpty);
      expect(const SearchFilters().query(withText: true)['sort'], isNull);
      expect(const SearchFilters(sort: SearchSort.popularity).query(withText: false)['sort'], isNull);
      expect(const SearchFilters(sort: SearchSort.popularity).query(withText: true)['sort'], 'popularity');

      final query = const SearchFilters(
        genre: drama,
        yearTo: 1979,
        minRating: 7,
        maxRating: 8.5,
        sort: SearchSort.oldest,
      ).query(withText: false);
      // Ranges (two-thumb sliders): the rating and « Mieux notés » are asked to the API (IMDb's
      // rating, else TMDb's).
      expect(query, {
        'genre': 18,
        'year_from': null,
        'year_to': 1979,
        'min_rating': 7,
        'max_rating': 8.5,
        'min_votes': null,
        'max_votes': null,
        'sort': 'oldest',
      });
      // The voters of that rating too; a filter: browsing without a text.
      const voters = SearchFilters(minVotes: 1000, maxVotes: 50000);
      expect(voters.query(withText: false)['min_votes'], 1000);
      expect(voters.query(withText: false)['max_votes'], 50000);
      expect((voters.hasTitleFilters, voters.canBrowse, voters.isDefault), (true, true, false));
      // « À voir » checks them like the API: both ends included, an unrated title left out.
      expect(voters.ratingWithin(7, 1000), isTrue);
      expect(voters.ratingWithin(7, 50001), isFalse);
      expect(voters.ratingWithin(null, 5000), isFalse);
      expect(const SearchFilters().ratingWithin(null, 0), isTrue);
      const years = SearchFilters(yearFrom: 2010, yearTo: 2019);
      expect([2009, 2010, 2019, 2020, null].map(years.yearWithin), [false, true, true, false, true]);
      expect(const SearchFilters(sort: SearchSort.rating).query(withText: true)['sort'], 'rating');
    });

    test('relevance needs a text; people stay without one (popular people)', () {
      const filters = SearchFilters(kind: SearchKind.person, sort: SearchSort.relevance);
      expect(filters.sortFor(withText: true), SearchSort.relevance);
      expect(filters.sortFor(withText: false), SearchSort.popularity);
      expect(filters.kind, SearchKind.person);
      expect(SearchSort.available(withText: false), isNot(contains(SearchSort.relevance)));
      // « Mieux notés »: offered with [withRating] (search page, « À voir »).
      expect(SearchSort.available(withText: true), isNot(contains(SearchSort.rating)));
      expect(SearchSort.available(withText: false, withRating: true), [
        SearchSort.popularity,
        SearchSort.rating,
        SearchSort.recent,
        SearchSort.oldest,
      ]);
      // Saved titles (« À voir », J'aime, vus): « Ajoutés récemment » and « Titre (A–Z) » too.
      expect(SearchSort.available(withText: false, withRating: true, saved: true).last, SearchSort.title);
      expect(SearchSort.popularity.labelFor(saved: true), 'Ajoutés récemment');
    });

    test('"Tout" offers the movie and TV genres once, sorted', () {
      expect(genresFor(SearchKind.all, genres).map((g) => g.name), [
        'Action',
        'Drame',
        'Horreur',
        'Science-Fiction & Fantastique',
      ]);
      expect(genresFor(SearchKind.tv, genres), [drama, scifiTv]);
    });
  });

  testWidgets('nothing searched: no results, no "Aucun résultat", nothing asked', (tester) async {
    final fake = await pumpSearch(tester);

    expect(find.text('Tendance tout'), findsNothing);
    expect(find.byType(PosterCard), findsNothing);
    expect(find.text('Alma Meyer'), findsNothing);
    expect(find.text('Aucun résultat'), findsNothing);
    expect(fake.titleQueries, isEmpty);
    expect(fake.searches, isEmpty);
    // No type chips (always « Tout »); the filters are there, ready for the search.
    expect(find.byType(FilterChipButton), findsNothing);
    expect(headerAction('Filtrer'), findsOneWidget);

    // One letter is not a search yet: nothing, and no "Aucun résultat".
    await typeQuery(tester, 'o');
    expect(find.byType(PosterCard), findsNothing);
    expect(find.text('Aucun résultat'), findsNothing);
    expect(fake.searches, isEmpty);
  });

  testWidgets('no text, but filters: the movies and TV shows that match them', (tester) async {
    final fake = await pumpSearch(tester);

    // « Les films d'horreur depuis 2010 notés 8 et plus »: the sliders' start thumbs, from 1900 and 0.
    await choose(tester, 'Genre', 'Horreur');
    await slide(tester, 'Années', start: 110);
    await slide(tester, 'Note', start: 16);
    expect((fake.searches.last.$1, fake.searches.last.$2.genre), ('', horror));
    // « Voir tout » of the movies: the same filters.
    await tapChip(tester, 'Films');
    final q = fake.titleQueries.last;
    expect((q.type, q.query, q.filters.genre, q.filters.yearFrom, q.filters.yearTo, q.filters.minRating), (
      MediaType.movie,
      '',
      horror,
      2010,
      null,
      8,
    ));
    expect(q.filters.query(withText: false), {
      'genre': 27,
      'year_from': 2010,
      'year_to': null,
      'min_rating': 8,
      'max_rating': null,
      'min_votes': null,
      'max_votes': null,
      'sort': null,
    });
    expect(find.byType(PosterCard), findsWidgets);
    // No relevance without a text.
    expect(headerAction('Trier : Popularité'), findsOneWidget);

    // "Tout": the movies and the TV shows, without people.
    await tapChip(tester, 'Tout');
    expect(fake.searches.last.$1, '');
    expect(find.text('Alma Meyer'), findsNothing);

    // Back to no filter: the empty page again, nothing more asked.
    await resetFilters(tester);
    final asked = fake.searches.length;
    expect(find.byType(PosterCard), findsNothing);
    expect(fake.searches.length, asked);
  });

  testWidgets('"Aucun résultat" only when a text finds nothing; emptying the field removes it', (tester) async {
    final fake = await pumpSearch(tester);

    await typeQuery(tester, 'introuvable');
    expect(fake.searches.last.$1, 'introuvable');
    expect(find.text('Aucun résultat'), findsOneWidget);
    expect(find.textContaining('Rien ne correspond à « introuvable »'), findsOneWidget);

    await tester.tap(find.byTooltip('Effacer'));
    await tester.pumpAndSettle();
    expect(find.text('Aucun résultat'), findsNothing);

    await typeQuery(tester, 'orbite');
    expect(find.text('Aucun résultat'), findsNothing);
    expect(find.byType(PosterCard), findsWidgets);
  });

  testWidgets('phone: with a text, a filtered grid of one type', (tester) async {
    final fake = await pumpSearch(tester);
    await typeQuery(tester, 'film');

    // "Séries": the TV shows come in a grid.
    await tapChip(tester, 'Séries');
    expect(find.bySemanticsLabel(RegExp('^Série 1-0,')), findsOneWidget);
    expect(find.text('Tendance tv'), findsNothing);

    await choose(tester, 'Genre', 'Drame');
    expect(fake.titleQueries.last.type, MediaType.tv);
    expect(fake.titleQueries.last.filters.genre, drama);
    expect(fake.titleQueries.last.query, 'film');
    expect(headerAction('Filtrer, filtres actifs'), findsOneWidget);

    // « Note » (0 to 10 by half points) and « Mieux notés », asked to the API.
    await slide(tester, 'Note', start: 6, end: -3);
    expect((fake.titleQueries.last.filters.minRating, fake.titleQueries.last.filters.maxRating), (3, 8.5));
    // « Votants », asked to the API too: 0, 100, 500, 1 000, 2 500, 5 000, 10 000…
    await slide(tester, 'Votants', start: 6);
    expect((fake.titleQueries.last.filters.minVotes, fake.titleQueries.last.filters.maxVotes), (10000, null));
    // Opened again: the menu says where it is; « Réinitialiser » then « Appliquer »: no limit.
    await tester.tap(headerAction('Filtrer'));
    await tester.pumpAndSettle();
    expect(find.text('Votants : ≥ ${formatCount(10000)}'), findsOneWidget);
    await tester.tap(find.textContaining('Votants :').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Réinitialiser').last);
    await tester.pump();
    expect(find.text('Sans limite de votants'), findsOneWidget);
    await tester.tap(find.text('Appliquer'));
    await tester.pumpAndSettle();
    // Still open, with the new value; a tap outside closes it.
    expect(find.text('Votants : tous'), findsOneWidget);
    await closeFilterMenu(tester);
    expect(fake.titleQueries.last.filters.minVotes, isNull);
    await choose(tester, 'Tri :', 'Mieux notés');
    expect(fake.titleQueries.last.filters.sort, SearchSort.rating);
    expect(headerAction('Trier : Mieux notés'), findsOneWidget);
    await choose(tester, 'Tri :', 'Plus récents');
    expect(fake.titleQueries.last.filters.sort, SearchSort.recent);
    expect(headerAction('Trier : Plus récents'), findsOneWidget);

    // « Réinitialiser les filtres »: the filters go, the order stays.
    await resetFilters(tester);
    expect(fake.titleQueries.last.filters.genre, isNull);
    expect(fake.titleQueries.last.filters.sort, SearchSort.recent);
    expect(headerAction('Filtrer, filtres actifs'), findsNothing);
  });

  testWidgets('a genre the new type does not have is dropped', (tester) async {
    await pumpSearch(tester);

    await choose(tester, 'Genre', 'Horreur');
    expect(headerAction('Filtrer, filtres actifs'), findsOneWidget);
    // TV shows have no "Horreur" genre on TMDb.
    await tapChip(tester, 'Séries');
    expect(headerAction('Filtrer, filtres actifs'), findsNothing);
    expect(headerAction('Filtrer'), findsOneWidget);
  });

  testWidgets('with a text: filtered results, "Pertinence" and « Voir tout » of the people', (tester) async {
    final fake = await pumpSearch(tester);

    await typeQuery(tester, 'orbite');
    expect(fake.searches.last, ('orbite', const SearchFilters()));
    expect(headerAction('Trier : Pertinence'), findsOneWidget);
    expect(find.text('Tendance tout'), findsNothing);
    expect(find.text('Alma Meyer'), findsOneWidget);

    // « Voir tout » of the people: genre, years, rating and order don't apply to them.
    await tapChip(tester, 'Personnes');
    expect(find.text('Alma Meyer'), findsWidgets);
    expect(headerAction('Filtrer'), findsNothing);
    expect(headerAction('Trier'), findsNothing);
    await tapChip(tester, 'Tout');

    // Both thumbs: 1900 → 2010, OK, this year → 2019.
    await slide(tester, 'Années', start: 110, end: -(DateTime.now().year - 2019));
    expect((fake.searches.last.$2.yearFrom, fake.searches.last.$2.yearTo), (2010, 2019));
    // A filtered search has no people.
    expect(find.text('Alma Meyer'), findsNothing);

    // Text erased: the people leave (nothing is searched).
    await tester.tap(find.byTooltip('Effacer'));
    await tester.pumpAndSettle();
    expect(find.text('Alma Meyer'), findsNothing);
    expect(find.text('Aucun résultat'), findsNothing);
  });

  testWidgets('Films, Séries, Personnes and Comptes are always shown, even empty', (tester) async {
    await pumpSearch(tester);
    await typeQuery(tester, 'rocky');

    expect(find.text('Rocky'), findsWidgets);
    for (final section in ['Films', 'Séries', 'Personnes', 'Comptes']) {
      await tester.scrollUntilVisible(find.text(section), 200, scrollable: pageScroll);
      expect(find.text(section), findsWidgets, reason: section);
    }
    expect(find.text('Aucune série ne correspond à « rocky ».'), findsOneWidget);
  });

  testWidgets('« Voir tout » of a section of "Tout": every result of that type', (tester) async {
    final fake = await pumpSearch(tester, accounts: const [SocialProfile(id: 4, username: 'maxime', name: 'Maxime')]);
    await typeQuery(tester, 'orbite');

    Finder seeAllButton(String section) =>
        find.byWidgetPredicate((w) => w is VxFocusable && w.semanticLabel == 'Voir tout : $section');
    Future<void> seeAll(String section) async {
      final button = seeAllButton(section);
      await tester.scrollUntilVisible(button, 200, scrollable: pageScroll);
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    // Films and Séries: the grid of that type, for the same text.
    await seeAll('Films');
    expect((fake.titleQueries.last.type, fake.titleQueries.last.query), (MediaType.movie, 'orbite'));
    expect(find.text('Film 1-0'), findsWidgets);
    expect(seeAllButton('Séries'), findsNothing);

    await tapChip(tester, 'Tout');
    await seeAll('Séries');
    expect((fake.titleQueries.last.type, fake.titleQueries.last.query), (MediaType.tv, 'orbite'));
    expect(find.text('Série 1-0'), findsWidgets);

    // Personnes and Comptes: their lists, without the titles.
    await tapChip(tester, 'Tout');
    await seeAll('Personnes');
    expect(find.text('Alma Meyer'), findsWidgets);
    expect(find.text('Le Phare'), findsNothing);

    await tapChip(tester, 'Tout');
    await seeAll('Comptes');
    expect(find.text('Maxime'), findsWidgets);
    expect(find.text('Le Phare'), findsNothing);
    expect(find.text('Alma Meyer'), findsNothing);
  });

  testWidgets('no « Chaînes TV » chip nor section (live TV removed)', (tester) async {
    await pumpSearch(tester);
    expect(find.byType(FilterChipButton), findsNothing);

    await typeQuery(tester, 'tf');
    expect(find.text('Alma Meyer'), findsOneWidget);
    expect(find.text('Chaînes TV'), findsNothing);
  });

  testWidgets('the grid loads the next page at its end', (tester) async {
    final fake = await pumpSearch(tester, totalPages: 3);
    await typeQuery(tester, 'film');
    await tapChip(tester, 'Films');
    Set<int> moviePages() => fake.titleQueries.where((q) => q.type == MediaType.movie).map((q) => q.page).toSet();
    expect(moviePages(), isNot(contains(3)));

    final page = find.descendant(of: find.byType(CustomScrollView), matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(find.bySemanticsLabel(RegExp('^Film 2-19,')), 400, scrollable: page);
    await tester.pumpAndSettle();
    expect(moviePages(), {1, 2, 3});

    // Last page reached: nothing more is asked.
    await tester.scrollUntilVisible(find.bySemanticsLabel(RegExp('^Film 3-19,')), 400, scrollable: page);
    await tester.pumpAndSettle();
    expect(moviePages(), {1, 2, 3});
  });

  testWidgets('large screen: no hero before a search, then the first result, then the selection', (tester) async {
    await pumpSearch(tester, size: const Size(1920, 1080));

    // Nothing searched: no carousel, no hero.
    expect(find.text('Tendance tout'), findsNothing);
    expect(find.textContaining('Résumé de'), findsNothing);

    await typeQuery(tester, 'orbite');
    expect(find.text('Résumé de Orbite orbite'), findsOneWidget);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.bySemanticsLabel(RegExp('^Le Phare,')).first));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(find.text('Résumé de Le Phare'), findsOneWidget);
  });
}
