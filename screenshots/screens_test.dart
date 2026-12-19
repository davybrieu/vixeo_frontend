// Screenshots of the main pages on a phone, a tablet, a laptop and a TV (support/harness.dart).
// Run: flutter test screenshots   → build/screenshots/*.png
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show EditableText;
import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';

/// The pages drawn on every device, by name: where they are, and whether one must be signed in.
const _pages = <(String, String?, bool)>[
  ('sign-in', null, false),
  ('home', null, true),
  ('title', '/title/movie/101', true),
  ('person', '/person/31', true),
  ('cinema', '/cinemas/grand-ecran-bastille', true),
  ('search', '/search', true),
  ('profile', '/profile', true),
  ('statistics', '/profile/statistics', true),
  ('settings', '/settings', true),
  ('change-email', '/profile/account/email', true),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppFonts);

  for (final device in Device.values) {
    for (final (name, location, signedIn) in _pages) {
      testWidgets('$name on ${device.label}', (tester) async {
        await pumpVixeo(tester, device, signedIn: signedIn, location: location);
        await capture(tester, name, device);
        await close(tester);
      });
    }

    // « Continuer avec l’e-mail »: the form under its button, then « Lien envoyé » (a code on TV).
    testWidgets('sign-in e-mail on ${device.label}', (tester) async {
      await pumpVixeo(tester, device, signedIn: false);
      await tester.ensureVisible(find.text('Continuer avec l’e-mail'));
      await tester.tap(find.text('Continuer avec l’e-mail'));
      await settle(tester);
      await tester.enterText(find.byType(EditableText), 'camille@exemple.fr');
      await settle(tester);
      await capture(tester, 'sign-in-email', device);
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await settle(tester);
      await capture(tester, 'sign-in-email-sent', device);
      await close(tester);
    });
  }
}
