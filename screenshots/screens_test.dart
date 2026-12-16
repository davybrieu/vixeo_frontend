// Screenshots of the main pages on a phone, a tablet, a laptop and a TV (support/harness.dart).
// Run: flutter test screenshots   → build/screenshots/*.png
import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';

/// The pages drawn on every device, by name: where they are, and whether one must be signed in.
const _pages = <(String, String?, bool)>[
  ('sign-in', null, false),
  ('home', null, true),
  ('title', '/title/movie/101', true),
  ('search', '/search', true),
  ('profile', '/profile', true),
  ('settings', '/settings', true),
  ('change-email', '/profile/account/email', true),
  ('sign-in-email', '/sign-in/email', false),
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
  }
}
