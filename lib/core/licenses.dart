import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Adds the licences of what is bundled without being a package (the fonts, the Lucide popcorn
/// icon, the flags) to Flutter's licence registry, next to the packages' ones that Flutter collects
/// itself. No page shows them since 01/12/2026 (developer's request: no « Licences » in
/// « Paramètres »); their texts stay bundled with the app (assets/licenses, assets/fonts).
void registerBundledLicenses() {
  LicenseRegistry.addLicense(() async* {
    for (final family in const ['Sora', 'Inter']) {
      yield LicenseEntryWithLineBreaks([
        '$family (police)',
      ], await rootBundle.loadString('assets/fonts/OFL-$family.txt'));
    }
    // Lucide's popcorn icon: the logo of Rotten Tomatoes' audience score (assets/images/ratings).
    yield LicenseEntryWithLineBreaks(['Lucide'], await rootBundle.loadString('assets/licenses/lucide-ISC.txt'));
    // The flags of the countries (« Où regarder », assets/images/flags).
    yield LicenseEntryWithLineBreaks(['flag-icons'], await rootBundle.loadString('assets/licenses/flag-icons-MIT.txt'));
  });
}
