import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vixeo/core/theme.dart';
import 'package:vixeo/core/widgets/add_slot.dart';
import 'package:vixeo/core/widgets/focusable.dart';
import 'package:vixeo/features/catalog/catalog_repository.dart';
import 'package:vixeo/features/catalog/models.dart';
import 'package:vixeo/features/library/add_titles_screen.dart';
import 'package:vixeo/features/library/library.dart';
import 'package:vixeo/features/search/search_filters.dart';
import 'package:vixeo/features/social/profile_view.dart';

Finder _pressable(String label) =>
    find.byWidgetPredicate((widget) => widget is VxFocusable && widget.semanticLabel == label);

final liked = <int>[];

class _Library extends LibraryController {
  @override
  Future<LibraryState> build() async => const LibraryState({});

  @override
  Future<void> setLiked(MediaItem item, bool value) async => liked.add(item.id);
}

const _rated = TitleRatings(imdb: SiteRating(8.8, 2400000), tmdb: SiteRating(8.4, 30000));

void main() {
  testWidgets('an empty section of mine is a dashed « + », a member’s is not shown', (tester) async {
    var added = 0;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: buildVixeoTheme(),
          home: Scaffold(
            body: Column(
              children: [
                ProfileTitlesSection(
                  title: 'Mes J’aime',
                  titles: const AsyncData([]),
                  compact: true,
                  emptyMessage: 'Rien',
                  onAdd: () => added++,
                  addLabel: 'Ajouter des titres à vos J’aime',
                ),
                const ProfileTitlesSection(
                  title: 'Ses J’aime',
                  titles: AsyncData([]),
                  compact: true,
                  emptyMessage: 'Rien non plus',
                ),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.text('Mes J’aime'), findsOneWidget);
    expect(find.byType(VxAddSlot), findsOneWidget);
    expect(find.text('Rien'), findsNothing);
    expect(find.text('Ses J’aime'), findsNothing);
    expect(find.text('Rien non plus'), findsNothing);

    await tester.tap(_pressable('Ajouter des titres à vos J’aime'));
    expect(added, 1);
  });

  testWidgets('the titles to add: their rating, « Filtrer », « Trier » and the heart on the right', (tester) async {
    liked.clear();
    final queries = <TitleQuery>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          libraryProvider.overrideWith(_Library.new),
          allGenresProvider.overrideWith((ref) async => const {MediaType.movie: <Genre>[], MediaType.tv: <Genre>[]}),
          titlesProvider.overrideWith((ref, q) async {
            queries.add(q);
            return Paged(
              items: [
                q.type == MediaType.movie
                    ? const MediaItem(id: 550, type: MediaType.movie, title: 'Fight Club', year: 1999, ratings: _rated)
                    : const MediaItem(id: 1399, type: MediaType.tv, title: 'Game of Thrones', year: 2011),
              ],
            );
          }),
        ],
        child: MaterialApp(
          theme: buildVixeoTheme(),
          home: const Scaffold(body: AddTitlesScreen(kind: AddTitlesKind.liked)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Ajouter à vos J’aime'), findsOneWidget);
    // Movies and TV shows mixed, browsed without a text.
    expect(queries.map((q) => (q.type, q.query, q.page)), containsAll([(MediaType.movie, '', 1), (MediaType.tv, '', 1)]));
    expect(find.text('Fight Club'), findsOneWidget);
    expect(find.text('Game of Thrones'), findsOneWidget);
    expect(find.textContaining('8,8'), findsOneWidget);
    expect(_pressable('Filtrer'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is VxFocusable && (w.semanticLabel ?? '').startsWith('Trier')), findsOneWidget);

    await tester.tap(_pressable('J’aime').first);
    await tester.pump();
    expect(liked, [550]);
  });

  test('the kinds of the page have their address', () {
    expect(addTitlesLocation(AddTitlesKind.liked), '/profile/add/liked');
    expect(AddTitlesKind.of('review'), AddTitlesKind.review);
    expect(AddTitlesKind.of('nope'), isNull);
    expect(const SearchFilters().isDefault, isTrue);
  });
}
