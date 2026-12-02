import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vixeo/core/theme.dart';
import 'package:vixeo/core/widgets/app_loading.dart';
import 'package:vixeo/core/widgets/common.dart';

/// One start-up loading only (developer's request): nothing in the web page before Flutter, then
/// the same logo on every screen of the start, never two loadings at once; no spinner, the logo
/// fades in and out (developer's request, 30/11/2026).
void main() {
  testWidgets('the start-up loading is shown alone', (tester) async {
    await tester.pumpWidget(MaterialApp(theme: buildVixeoTheme(), home: const AppLoading()));
    expect(find.byType(AppLoading), findsOneWidget);
    expect(find.byType(VxLogo), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('the logo fades in and out while it loads', (tester) async {
    await tester.pumpWidget(MaterialApp(theme: buildVixeoTheme(), home: const AppLoading()));
    // Its own fade (the page transition has one too).
    double opacity() => tester
        .widget<FadeTransition>(find.descendant(of: find.byType(AppLoading), matching: find.byType(FadeTransition)))
        .opacity
        .value;
    final seen = <double>{};
    for (var i = 0; i < 16; i++) {
      seen.add(opacity());
      await tester.pump(AppLoading.period ~/ 16);
    }
    expect(seen.reduce((a, b) => a < b ? a : b), closeTo(AppLoading.faintest, 0.05));
    expect(seen.reduce((a, b) => a > b ? a : b), closeTo(1, 0.05));
  });

  testWidgets('less motion: the logo fully shown, still', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildVixeoTheme(),
        home: const MediaQuery(data: MediaQueryData(disableAnimations: true), child: AppLoading()),
      ),
    );
    final fade = tester.widget<FadeTransition>(
      find.descendant(of: find.byType(AppLoading), matching: find.byType(FadeTransition)),
    );
    expect(fade.opacity.value, closeTo(1, 1e-9));
    await tester.pump(AppLoading.period ~/ 3);
    expect(fade.opacity.value, closeTo(1, 1e-9));
    // Nothing animates: the test can settle.
    await tester.pumpAndSettle();
  });


}
