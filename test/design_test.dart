import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vixeo/app.dart';
import 'package:vixeo/core/design.dart';
import 'package:vixeo/core/device/layout.dart';
import 'package:vixeo/core/theme.dart';
import 'package:vixeo/core/widgets/common.dart';
import 'package:vixeo/core/widgets/form_field.dart';
import 'package:vixeo/core/widgets/logo_shapes.dart';
import 'package:vixeo/core/widgets/page_header.dart';
import 'package:vixeo/features/account/devices_screen.dart';
import 'package:vixeo/features/auth/models.dart';
import 'package:vixeo/features/auth/session.dart';
import 'package:vixeo/features/catalog/catalog_repository.dart';
import 'package:vixeo/features/catalog/models.dart';
import 'package:vixeo/features/catalog/widgets.dart';
import 'package:vixeo/features/library/library.dart';
import 'package:vixeo/features/library/my_list_screen.dart';
import 'package:vixeo/features/profiles/profile_preferences_screen.dart';
import 'package:vixeo/features/profiles/profile_settings_screen.dart';
import 'package:vixeo/features/profiles/settings_rows.dart';
import 'package:vixeo/core/widgets/focusable.dart';
import 'package:vixeo/features/search/search_screen.dart';
import 'package:vixeo/features/tmdb/tmdb.dart';

// The design charter (docs/charte-graphique.md) applied: the main pages share their header.

class Favorites extends LibraryController {
  @override
  Future<LibraryState> build() async => LibraryState({
    for (final (i, id) in [1, 2].indexed)
      'tmdb|movie:$id': ProfileItem(
        source: 'tmdb',
        itemId: 'movie:$id',
        type: 'movie',
        title: 'Film $id',
        isFavorite: true,
        favoritedAt: DateTime(2026, 11, 1 + i),
      ),
  });
}

/// Signed in with a profile, no storage, no network.
class WithProfile extends SessionController {
  @override
  SessionState build() => const SessionState(
    status: SessionStatus.signedIn,
    token: 't',
    profile: Profile(id: 1, name: 'Davy'),
  );
}


/// Title pages asked one by one (there should be none), and batches of titles.
final titleRequests = <(MediaType, int)>[];
final batches = <String>[];

Future<void> pumpPage(
  WidgetTester tester,
  Widget page, {
  List<Override> overrides = const [],
  Size size = const Size(390, 844),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  titleRequests.clear();
  batches.clear();
  await tester.pumpWidget(
    ProviderScope(
      // A new scope per page: the overrides differ from one page to the next.
      key: UniqueKey(),
      overrides: [
        allGenresProvider.overrideWith((ref) async => const {MediaType.movie: <Genre>[], MediaType.tv: <Genre>[]}),
        titlesProvider.overrideWith((ref, q) async => const Paged(items: <MediaItem>[])),
        titleProvider.overrideWith((ref, key) async {
          titleRequests.add(key);
          return TitleDetails(id: key.$2, type: key.$1, title: 'Titre');
        }),
        titlesByIdProvider.overrideWith((ref, ids) async {
          batches.add(ids);
          return {
            for (final key in ids.split(','))
              (type: MediaType.movie, id: int.parse(key.split(':').last)): MediaItem(
                id: int.parse(key.split(':').last),
                type: MediaType.movie,
                title: 'Film ${key.split(':').last}',
                logoUrl: 'https://image.tmdb.org/t/p/w500/logo${key.split(':').last}.png',
                logoAspectRatio: 3,
              ),
          };
        }),
        libraryProvider.overrideWith(Favorites.new),
        myReviewsProvider.overrideWith((ref, key) async => const Paged<RatedItem>(items: [])),
        ...overrides,
      ],
      child: MaterialApp(
        shortcuts: remoteShortcuts,
        actions: remoteActions,
        theme: buildVixeoTheme(),
        home: Scaffold(body: page),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Where the title, the search field and « Filtrer » (top right, developer's request, 09/12/2026)
/// of a page header are.
List<double> headerLayout(WidgetTester tester, String title) {
  final filter = find.byWidgetPredicate((w) => w is VxFocusable && (w.semanticLabel ?? '').startsWith('Filtrer'));
  return [
    tester.getTopLeft(find.text(title)).dy,
    tester.getTopLeft(find.byType(VxSearchField)).dy,
    tester.getTopLeft(filter).dy,
    tester.getTopLeft(find.byType(VxSearchField)).dx,
  ];
}

void main() {
  // Developer's request, 16/12/2026: every field like those of « Modifier le profil ».
  testWidgets('a field: its name in small capitals above it, filled, no border until it has the focus', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildVixeoTheme(),
        home: Scaffold(
          body: Builder(
            builder: (context) => VxField(
              label: 'Nouvelle adresse e-mail',
              child: TextField(decoration: vxFieldDecoration(context, hint: 'nom@exemple.fr')),
            ),
          ),
        ),
      ),
    );
    final label = find.text('NOUVELLE ADRESSE E-MAIL');
    expect(label, findsOneWidget);
    expect(tester.getBottomLeft(label).dy, lessThanOrEqualTo(tester.getTopLeft(find.byType(TextField)).dy));
    final decoration = tester.widget<TextField>(find.byType(TextField)).decoration!;
    expect(decoration.labelText, isNull);
    expect(decoration.filled, isTrue);
    expect(decoration.enabledBorder!.borderSide, BorderSide.none);
    expect(decoration.focusedBorder!.borderSide.color, VxColors.accent);
  });

  test('no field of the app has its name inside its border (labelText)', () {
    final offenders = [
      for (final file in Directory('lib').listSync(recursive: true).whereType<File>())
        if (file.path.endsWith('.dart') && RegExp(r'labelText\s*:').hasMatch(file.readAsStringSync())) file.path,
    ];
    expect(offenders, isEmpty);
  });

  testWidgets('Recherche and À voir share the same header and spacing', (tester) async {
    await pumpPage(tester, const SearchScreen());
    expect(find.byType(VxPageHeader), findsOneWidget);
    final search = headerLayout(tester, 'Recherche');

    await pumpPage(tester, const MyListScreen());
    expect(find.byType(VxPageHeader), findsOneWidget);
    final myList = headerLayout(tester, 'À voir');

    expect(myList, search);
  });

  testWidgets('« À voir » asks its titles in one request, never one per card', (tester) async {
    await pumpPage(tester, const MyListScreen());

    expect(batches, ['movie:1,movie:2']);
    expect(titleRequests, isEmpty);
    expect(find.byType(PosterCard), findsNWidgets(2));
  });

  test('TMDb images are asked at the size they are shown', () {
    expect(tmdbImageSize('https://image.tmdb.org/t/p/w500/abc.png', 'w300'), 'https://image.tmdb.org/t/p/w300/abc.png');
    expect(
      tmdbImageSize('https://image.tmdb.org/t/p/original/abc.png', 'w300'),
      'https://image.tmdb.org/t/p/w300/abc.png',
    );
    expect(tmdbImageSize(null, 'w300'), isNull);
  });

  testWidgets('the gaps of the charter, on a phone and on a TV', (tester) async {
    Future<Layout> layoutAt(double width) async {
      late Layout layout;
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(size: Size(width, 900)),
          child: Builder(
            builder: (context) {
              layout = Layout.of(context);
              return const SizedBox();
            },
          ),
        ),
      );
      return layout;
    }

    final phone = await layoutAt(390);
    expect(
      [phone.sectionGap, phone.titleGap, phone.introGap, phone.listGap, phone.cardGap, phone.gutter],
      [24, 12, 16, 12, 10, 20],
    );
    final tv = await layoutAt(1920);
    expect([tv.sectionGap, tv.titleGap, tv.introGap, tv.listGap, tv.cardGap, tv.gutter], [36, 22, 24, 18, 28, 96]);
  });

  testWidgets('an empty state is centered like « Page introuvable », also in a page that scrolls', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Future<double> centerOf(Widget body) async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: body)));
      await tester.pumpAndSettle();
      return tester.getCenter(find.byIcon(Icons.visibility_outlined)).dy;
    }

    const empty = EmptyState(icon: Icons.visibility_outlined, title: 'Aucun abonnement ne l’a encore vu');
    final page = await centerOf(empty);
    // Under a title, in a list: centered in the room left down to the page's bottom margin (32).
    final inList = await centerOf(ListView(children: [const SizedBox(height: 100), empty]));
    final inPage = await centerOf(const Column(children: [SizedBox(height: 100), Expanded(child: empty)]));
    expect(inList, closeTo(inPage - 16, 1));
    expect(inList, greaterThan(page));
    // Something follows it: its own height, right under the title.
    final kept = await centerOf(
      ListView(
        children: const [
          SizedBox(height: 100),
          EmptyState(icon: Icons.visibility_outlined, title: 'Liste vide', fill: false),
        ],
      ),
    );
    expect(kept, lessThan(inList - 100));
  });

  testWidgets('the end of a page stays clear of the tab bar', (tester) async {
    late double bottom;
    await tester.pumpWidget(
      MediaQuery(
        // A phone, with the 66 px of the tab bar in the media padding.
        data: const MediaQueryData(size: Size(390, 844), padding: EdgeInsets.only(bottom: 66)),
        child: Builder(
          builder: (context) {
            bottom = pageBottomPadding(context);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(bottom, 32 + 66);
  });

  testWidgets('every page has the same header: back arrow, title just after it, at the height of the tabs\' titles', (
    tester,
  ) async {
    await pumpPage(tester, const SearchScreen());
    final search = tester.getRect(find.text('Recherche'));
    // A tab: the title on the page margin.
    expect(search.left, 20);

    // Opened from the profile page on a phone: the back arrow on the left of the title.
    await pumpPage(tester, const ProfileSettingsScreen(), overrides: [sessionProvider.overrideWith(WithProfile.new)]);
    expect(find.byType(VxBackButton), findsOneWidget);
    final back = tester.getRect(find.byType(VxBackButton));
    final arrow = tester.getRect(find.descendant(of: find.byType(VxBackButton), matching: find.byType(Icon)));
    final title = tester.getRect(find.text('Paramètres'));
    // The arrow drawn on the page margin, the title just after it, all on the line of the tabs' titles.
    expect(arrow.left, 20);
    expect(title.left - back.right, inInclusiveRange(0, 8));
    expect(title.center.dy, closeTo(search.center.dy, 0.5));
    expect(back.center.dy, closeTo(title.center.dy, 0.5));
  });

  testWidgets('settings: the groups\' titles, rows and footers line up inside the groups', (tester) async {
    // A phone wide enough for the test font (wider than Inter).
    const phone = Size(520, 1200);
    await pumpPage(
      tester,
      const ProfilePreferencesScreen(),
      overrides: [sessionProvider.overrideWith(WithProfile.new)],
      size: phone,
    );
    final group = tester.getRect(find.byType(SettingsGroup).first);
    expect(group.left, 20);
    // 14 from the edges of the group (compact since 01/12/2026).
    expect(tester.getTopLeft(find.text('LANGUES')).dx, group.left + 14);
    expect(tester.getTopLeft(find.byType(SettingsIcon).first).dx, group.left + 14);
    expect(tester.getTopLeft(find.textContaining('synchronisées entre vos appareils')).dx, group.left + 14);

    await pumpPage(
      tester,
      const DevicesScreen(),
      overrides: [
        sessionProvider.overrideWith(WithProfile.new),
        devicesProvider.overrideWith((ref) async => const [Device(id: 1, name: 'Vixeo Web', current: true)]),
      ],
      size: phone,
    );
    expect(
      tester.getTopLeft(find.textContaining('180 jours')).dx,
      tester.getTopLeft(find.byType(SettingsGroup)).dx + 14,
    );
    expect(find.bySemanticsLabel(RegExp('^Vixeo Web. Cet appareil')), findsOneWidget);
  });

  test('texts are drawn 10 % smaller than the sizes they are given', () {
    expect(VxText.body(15).fontSize, closeTo(13.5, 0.001));
    expect(VxText.title(28).fontSize, closeTo(25.2, 0.001));
    expect(VxText.size(20), closeTo(18, 0.001));
    expect(buildVixeoTheme().textTheme.bodyMedium?.fontSize, closeTo(12.6, 0.001));
  });

  testWidgets('the logo keeps the height of the former one and is read « Vixeo »', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Center(child: VxLogo(size: 40))));
    expect(find.bySemanticsLabel('Vixeo'), findsOneWidget);
    final size = tester.getSize(find.descendant(of: find.byType(VxLogo), matching: find.byType(CustomPaint)));
    // brand/vixeo-logo.svg is about 334 × 80 (LogoShapes); a size of 76.1 draws it 80 high.
    expect(size.height, closeTo(80 * 40 / 76.1, 0.01));
    expect(size.width, closeTo(LogoShapes.width * 40 / 76.1, 0.01));
    expect(LogoShapes.width / LogoShapes.height, closeTo(4.18, 0.05));
  });

  test('network images are decoded at the size they are shown, not the file\'s', () {
    // A 300-wide poster card on a TV (pixel ratio 1): about 300 pixels, rounded up to 128.
    expect(NetImage.decodeWidth(const BoxConstraints.tightFor(width: 300, height: 450), 1, BoxFit.contain), 384);
    // A covering image may be wider than its box: a 16:9 backdrop in a tall box (phone hero).
    expect(NetImage.decodeWidth(const BoxConstraints.tightFor(width: 400, height: 800), 2, BoxFit.cover), 2944);
    // Twice the pixels on a phone.
    expect(NetImage.decodeWidth(const BoxConstraints.tightFor(width: 1000, height: 100), 2, BoxFit.cover), 2048);
    // No width to go by: the file's size.
    expect(NetImage.decodeWidth(const BoxConstraints(), 1, BoxFit.cover), isNull);
  });
}
