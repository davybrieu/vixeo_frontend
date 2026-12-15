import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vixeo/core/theme.dart';
import 'package:vixeo/core/widgets/common.dart';
import 'package:vixeo/features/auth/poster_wall.dart';

/* The animated background of the sign-in pages: the trending posters of the API, in columns. */

Widget _app(List<String> posters) => ProviderScope(
  overrides: [welcomePostersProvider.overrideWith((ref) async => posters)],
  child: MaterialApp(
    theme: buildVixeoTheme(),
    home: const Scaffold(body: PosterWallBackground()),
  ),
);

void main() {
  testWidgets('a wall of the trending posters, moving', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app([for (var i = 0; i < 12; i++) 'https://image.tmdb.org/t/p/w342/p$i.jpg']));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    final images = tester.widgetList<NetImage>(find.byType(NetImage, skipOffstage: false)).toList();
    expect(images, isNotEmpty);
    expect(images.map((image) => image.url).toSet().length, 12);

    // It moves: the first poster is not at the same place a few seconds later.
    final first = find.byType(NetImage, skipOffstage: false).first;
    final before = tester.getTopLeft(first);
    await tester.pump(const Duration(seconds: 5));
    expect(tester.getTopLeft(first), isNot(before));

    // Gone before the end of the test: no clock left running.
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('without posters, the plain background only', (tester) async {
    await tester.pumpWidget(_app(const []));
    await tester.pumpAndSettle();
    expect(find.byType(NetImage), findsNothing);
  });
}
